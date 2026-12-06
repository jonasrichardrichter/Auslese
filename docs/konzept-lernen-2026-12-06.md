# Konzept: Lernen und Begründungen

Stand 06.12.2026, Code-Stand `a962ad8`. Betrifft `Core/Ranking/` (Ranker, Preferences, Learning),
`UI/Components/Labels.swift`, `UI/Components/PhotoViews.swift` (`Explanation`) und
`UI/Settings/LearningPane.swift`.

> **Umgesetzt** (06.12.2026): R1–R6, S0–S4 vollständig. Messung mit `scripts/measure.sh learn` (252
> Mock-Gruppen, Nutzer mit verstecktem Geschmack „wärmerer Weißabgleich“): Top-1-Treffer in der
> zweiten Hälfte 69 % mit dem paarweisen Stil (λ = 0,3), 57 % mit dem alten Create-ML-Klassifikator,
> 35 % nur mit Gewichten. Mit einem Drittel zufälliger Entscheidungen 57 %; ohne Geschmack nicht
> schlechter als die Standardgewichte. Auf der fertigen Mock-Bibliothek (mit Dokumenten, Reihen und
> Fehlaufnahmen, 228 Gruppen) 74 % gegenüber 44 % nur mit Gewichten. Der Stil wirkt ab etwa 20 Gruppen
> statt ab etwa 150. Korrekturen doppelt zu zählen (S4) bringt bei klarem Geschmack rund 4
> Prozentpunkte, bei verrauschtem 2,5, und ist deshalb drin. Abweichung vom Konzept: Der Stil wird
> *gemeinsam* mit den Gewichten gefittet (eine Regression, Stil als Rest jenseits der benannten
> Signale), sein Gewicht ist fest 1; S3 zählt aus den gespeicherten Beispielen (`corrected`) statt aus
> `StoredCleanup`.

Kurz: Die Signal-Gewichte lernen gut. Der persönliche Stil kann so, wie er gebaut ist, innerhalb
einer Gruppe kaum etwas unterscheiden, deshalb sieht man ihn nicht. Die Begründungen zeigen auf
jedem Chip ✓ oder ✗ statt eines eigenen Symbols und nennen dieselbe Sache oft zweimal.

---

## Teil 1: Persönlicher Stil

### Was heute passiert

`StyleModel` ist ein Create-ML-Netz (eine versteckte Schicht, 32 Neuronen). Es lernt pro Foto
„behalten“ oder „löschen“ aus dem Feature Print und startet erst nach 20 Gruppen, in denen etwas
behalten *und* etwas gelöscht wurde. Seine Ausgabe (0…1) ist das Signal `style`, dessen Gewicht
die Bradley–Terry-Regression mitlernt.

### Warum man ihn nicht sieht

1. **Der Print ist innerhalb einer Gruppe fast gleich.** Genau deshalb wurden die Fotos ja
   gruppiert: Abstand unter 0,35 bis 0,65, andere Szenen ab 0,67. Dazu wird der Print absichtlich
   auf einer 128-px-Kopie berechnet, damit er Unschärfe übersieht. Das Netz sieht also vor allem,
   *welche Szene* es ist, und kaum, *welches Foto der Szene*.
2. **Das Netz lernt das Falsche.** Es lernt pro Foto „behalten oder nicht“ über alle Gruppen
   hinweg. Gelernt wird so die Behalte-Quote einer Szene: In einer Serie aus 10 Fotos wird 1
   behalten, in einem Paar 1 von 2. Diese Quote ist für alle Fotos einer Gruppe gleich und sagt
   über die Reihenfolge darin nichts aus.
3. **Kleine Unterschiede gehen unter.** `Ranker.features` teilt durch `max(Spanne, 0,4)`. Liegen
   die Stil-Werte in einer Gruppe bei 0,48 und 0,52, ergibt das 0,1: zu wenig für eine Begründung
   (Schwelle 0,35) und, mal Gewicht 0,5, nur 0,05 Punkte Abstand (`goodGap` ist 0,5).
4. **Der Start kommt spät und unbemerkt.** Vor Gruppe 20 passiert gar nichts. Danach ändert sich
   die Reihenfolge nur, wenn der Stil-Wert in einer Gruppe um mindestens 0,14 streut, und das ist
   selten (siehe 1.).

Punkte 1 bis 3 sind eine begründete Vermutung, keine Messung. Schritt S0 misst sie, bevor etwas
umgebaut wird.

### Vorschlag

**S0 – Messen, bevor wir bauen.** Wir brauchen ein Werkzeug, das zeigt, ob das Lernen
greift. Dazu bekommt `MockSource` einen versteckten Geschmack, den kein benanntes Signal abbildet
(z. B. „Motiv eher links“ oder „wärmerer Farbton“). Ein simulierter Nutzer behält in jeder
Gruppe das Foto mit diesem Merkmal. Eine neue Mess-Suite `LearningTests` (nur über
`scripts/measure.sh learn`) bewertet Gruppen nacheinander, lernt nach jeder Bestätigung und gibt
aus:

- Top-1-Treffer (unser Bestes = das behaltene Foto) über die Zeit: ohne Lernen, nur Gewichte,
  Gewichte + Stil,
- Streuung der Stil-Werte innerhalb einer Gruppe im Vergleich zur Streuung zwischen Gruppen
  (bestätigt oder widerlegt die Punkte 1 bis 3),
- ab wie vielen Gruppen der Stil spürbar wird.

Das ist auch die Antwort auf „Stil, den ich noch nicht gesehen habe“: Der Test prüft
genau einen Geschmack, den die Gewichte nicht abbilden können.

**S1 – Den Stil innerhalb der Gruppe lernen (paarweise).** Wir ersetzen den Klassifikator durch
dieselbe Bradley–Terry-Regression, die schon die Gewichte lernt, jetzt aber auf den
*Differenzen* der Prints innerhalb einer Gruppe: Für jedes Paar aus behaltenem Foto k und
gelöschtem Foto d soll gelten v·(print_k − print_d) > 0.

- Ein Fakt der ganzen Szene (Was ist zu sehen? Wie viele Fotos hat die Gruppe?) fällt in der
  Differenz heraus. Übrig bleibt die Richtung „so sehen *deine* Favoriten innerhalb
  vergleichbarer Aufnahmen aus“ (enger geschnitten, mittiger, heller, …). Eine Richtung
  überträgt sich auch auf Szenen, die noch nie bewertet wurden.
- Bewertet wird weiterhin jedes Foto einzeln mit `style = v·print`. Damit bleibt
  `Grouper.Memo.styleScores` wie es ist, eine Gruppe braucht keinen Kontext.
- Code: Die Gradientenschleife aus `Preferences.train` wird zu einer gemeinsamen Funktion
  (Paare, Prior, Regularisierung, Grenzen). Gewichte: Prior = Default, Grenzen 0…4. Stil:
  Prior 0, keine Grenzen, stärkere Regularisierung. `StyleModel` speichert dann nur noch `v`
  (768 Floats). `CreateMLComponents` fällt weg.
- Der Wert ist ein Logit, also kein 0…1 mehr. `Signal.style.scale` wird 1 (eine Logit-Einheit
  bedeutet etwa 73 % Vorliebe) statt 0,4.
- `minimumGroups` sinkt von 20 auf den Wert, den S0 als sicher ausweist (erwartet sind etwa 8).
  Der Grund: Mit Prior 0 und Regularisierung bleibt `v` am Anfang klein, ein früher Start schadet
  also nicht.

Sollte das lineare Modell in S0 nicht reichen, ist der nächste Schritt dasselbe Ziel mit einem
kleinen Netz auf den Differenzen (RankNet), nicht wieder ein Klassifikator.

**S2 – Den Stil sichtbar machen, wo er entscheidet.** Der Ranker rechnet die Reihenfolge einmal
ohne `style`. Ist danach ein anderes Foto vorn, hat der Stil entschieden. Dann steht beim besten
Foto „Eher dein Stil“ als *erste* Begründung, mit Tooltip „Vorne, weil es den Fotos ähnelt, die
du behältst“. Das sind wenige Zeilen in `Ranker.rank`. Sonst bleibt der Stil eine Begründung wie
jede andere.

**S3 – Lernpane zeigt, ob es wirkt.** `StyleCard` zeigt heute „wartet“ oder „aktiv seit N Fotos“.
Neu kommt eine ehrliche Zeile dazu, aus Daten, die wir schon haben (`StoredCleanup.agreed` und
`groups`): „Bei den letzten 50 Gruppen hast du 41-mal genau den Vorschlag behalten.“ Steigt die
Zahl, sieht man das Lernen.

**S4 (optional, nur wenn S0 es zeigt) – Korrekturen stärker gewichten.** Nimmt jemand den
Vorschlag einfach an, lernt das Modell nur seine eigene Wahl zurück. Gruppen, in denen der
Nutzer etwas umgestellt hat, sagen mehr. `StoredExample` bekäme dafür `corrected: Bool`, und
korrigierte Gruppen zählen doppelt. Das braucht ein `SchemaV2` mit leichter Migration. Deshalb
nur, wenn der Messlauf einen klaren Gewinn zeigt.

**Bewusst nicht:** eigene Gewichte je Szenentyp (Personen, Landschaft). Fehlt ein Signal, ist
seine Differenz schon heute 0, Gesichts-Signale stören also Landschaften nicht. Ebenfalls nicht:
ein zweiter, höher aufgelöster Print nur für den Stil. Er würde jede Analyse verteuern und einen
kompletten Neu-Scan auslösen (`Analyzer.version`). Erst wenn S0 zeigt, dass 128 px nicht reichen.

---

## Teil 2: Begründungen

### Befund

| # | Was | Wo | Beispiel |
|---|---|---|---|
| B1 | Jeder Chip zeigt ✓ (bestes Foto) oder ✗ (alle anderen), nie das Symbol des Signals. Die Signal-Symbole erscheinen nur in den Einstellungen. | `Explanation.reasons` | „✓ Augen offen · ✓ Schärfer · ✓ Bessere Belichtung“: drei gleiche Häkchen |
| B2 | ✓ auf dem Chip ist dasselbe Zeichen wie das Behalten-Badge. ✗ sieht aus wie „wird gelöscht“, auch bei einem „Gut“-Foto, das behalten wird. | `VerdictBadge`, `Explanation` | „👍 Gut“ und „✗ Weniger scharf“ auf einem behaltenen Foto |
| B3 | Verwandte Signale erscheinen nebeneinander, weil sie mitlaufen. | `Ranker.differences` | „Schärfer · Schärferes Gesicht“, „Bessere Komposition · Motiv gut platziert“, „Mehr Kontrast · Farbiger“ |
| B4 | Gelernt ersetzt das Richtungs-Symbol durch ✨. Stärke und Schwäche sehen dann gleich aus. ✨ steht außerdem für den Lern-Header, 🪄 für den Stil. | `Explanation.reasons`, `LearningPane` | „✨ Weniger scharf“ |
| B5 | Widerspruch beim lustigen Moment | `Ranker.rank` | „🎉 Witziger Moment · ✗ Weniger Lächeln“ (so steht es sogar in der Vorschau) |
| B6 | „Bessere Komposition“ ist Visions *Gesamt*-Ästhetik, „Motiv gut platziert“ die eigentliche Komposition: zwei Begriffe für Ähnliches, einer davon falsch. „Gesicht besser erfasst“ ist Fachsprache. | `Localizable.xcstrings` | |
| B7 | Symbol-Dopplungen: `face.smiling` steht für *Gesichtserfassung*, nicht für Lächeln (das hat `mouth`). `camera.viewfinder` (Ästhetik) ist in Fotos das Symbol für Bildschirmfotos. | `Signal.symbol` | |
| B8 | Bestes und Zweitbestes spiegeln sich. | `Ranker.rank` | Bestes: „Augen offen“, Zweites: „Augen geschlossen“ |
| B9 | Ein Signal, dessen Gewicht das Lernen auf 0 gesetzt hat, wird trotzdem als Begründung genannt. `differences` filtert nur nach dem Unterschied, nicht nach dem Gewicht. | `Ranker.differences` | „Farbiger“, obwohl Farbe dir egal ist |

### Vorschlag

**R1 – Signal-Familien: höchstens eine Begründung je Familie.** `Signal` bekommt in `Core/` eine
`family`. In `differences` bleibt je Familie nur das stärkste Signal, und nur Signale mit
Gewicht > 0 dürfen genannt werden (B9). Das beste Foto zeigt höchstens 2 Stärken (heute 3), die
anderen höchstens 2 Schwächen.

| Familie | Signale | Chip-Symbol |
|---|---|---|
| Schärfe | sharpness, faceSharpness | `dot.viewfinder`, `person.fill.viewfinder` |
| Augen | eyesOpen, othersEyesOpen | `eye`, `eyes`; geschlossen: `eye.slash` |
| Gesicht | faceQuality, othersFaceQuality | `person.crop.square`, `person.2` |
| Ausdruck | smile | `face.smiling` |
| Licht & Farbe | exposure, contrast, colorfulness | `sun.max`, `circle.lefthalf.filled`, `paintpalette` |
| Bildaufbau | aesthetics, framing, horizon | `photo.artframe`, `squareshape.split.3x3`, `level` |
| Technik | lensClean, resolution | `drop`, `arrow.up.left.and.arrow.down.right` |
| Persönlich | favorite, style | `heart.fill`, `wand.and.stars` |

Alle Symbole sind auf macOS 27 geprüft. Kein Symbol kommt doppelt vor. ✓ (Behalten), 🗑
(Löschen), ★ (Bestes), ✨ (Lernen-Bereich) und `camera.viewfinder` (künftig Bildschirmfotos)
bleiben ihren eigenen Bedeutungen vorbehalten.

**R2 – Der Chip zeigt das Signal, die Farbe zeigt die Richtung.** Jeder Begründungs-Chip zeigt
das Symbol seines Signals. Bei Stärken ist das Symbol grün, bei Schwächen orange, also dieselben
Farben wie die Einstufungen „Gut“ und „Schwächer“. Damit fallen ✓ und ✗ aus den Begründungen weg
(B1, B2). „Augen geschlossen“ bekommt `eye.slash` als Warnung.

**R3 – Gelernt ist eine Tönung, kein Symbol.** Hat das eigene Verhalten eine Begründung
wichtiger gemacht, bekommt ihr Chip die Markenfarbe Indigo als Glas-Tönung (`CaptionChip` kann
`tint` schon, siehe Fun-Chip). Symbol und Richtung bleiben stehen, der Tooltip „Vorne, weil dir
„Offene Augen“ wichtiger ist“ bleibt (B4). Indigo heißt dann überall: „Das hat Auslese von dir
gelernt“, im Lernpane ebenso wie auf dem Chip.

**R4 – Kein Widerspruch beim lustigen Moment.** Ist ein Foto der lustige Moment, entfallen bei
ihm die Ausdrucks-Schwächen (Familie „Ausdruck“). Das ist eine Filterzeile in `Ranker.rank`
(B5).

**R5 – Eigene Schwächen vor gespiegelten.** Die Spiegelung bleibt bewusst erhalten: Jede Karte
muss allein verständlich sein, in der Vollansicht, im Filmstreifen und bei VoiceOver. Bei den
übrigen Fotos rücken aber Schwächen, die das beste Foto schon als Stärke nennt, *hinter* die
eigenen. Foto 3 zeigt also zuerst, was speziell mit ihm nicht stimmt. Gespiegelt wird nur, wenn
sonst nichts bleibt. Das ist eine stabile Sortierung in `rank` (B8).

**R6 – Klarere Wörter** (en/de; fr/es werden entsprechend übersetzt):

| Key | heute | neu |
|---|---|---|
| `signal.aesthetics` | Composition / Komposition | Overall look / Gesamteindruck |
| `reason.better_composition` | Better composition / Bessere Komposition | More appealing / Ansprechender |
| `reason.weaker_composition` | Weaker composition / Schwächere Komposition | Less appealing / Weniger ansprechend |
| `reason.subject_well_placed` | Subject well placed / Motiv gut platziert | Subject better placed / Motiv besser platziert |
| `reason.better_face` | Better face capture / Gesicht besser erfasst | Face shown better / Gesicht besser zu sehen |
| `reason.weaker_face` | Weaker face capture / Gesicht schlechter erfasst | Face shown less well / Gesicht schlechter zu sehen |
| `reason.others_look_better/worse` | Others look better / Andere sehen besser aus | Others shown better / Andere besser zu sehen |
| `reason.flatter` | Flatter / Flauer | Less contrast / Weniger Kontrast |

Die Keys bleiben, nur die Werte ändern sich. Dadurch bleiben die generierten Symbole stabil.

### Betroffene Stellen

`Core/Ranking/Ranker.swift` (family, differences, R4, R5, S2), `Core/Ranking/Preferences.swift`
und `Learning.swift` (S1), `UI/Components/Labels.swift` (Symbole), `UI/Components/PhotoViews.swift`
(`Explanation.reasons`, Chip-Tönung), `UI/Settings/LearningPane.swift` (S3),
`Localizable.xcstrings`. Tests: `RankerTests` (Familien, Fun-Filter, Spiegel-Sortierung),
`ExplanationTests` (Symbole und Tönung), `PreferencesTests` (gemeinsame Regression), neu
`Tooling/LearningTests`. Die Reihenfolge von `Signal` ändert sich nicht, gespeicherte Beispiele
bleiben gültig.

### Reihenfolge

1. **R1–R6**: klein, sofort sichtbar, kein Datenrisiko. Ein Commit `feat(review): …`.
2. **S0**: der Messlauf, danach Entscheidung mit Zahlen.
3. **S1 + S2**: paarweiser Stil und „Stil hat entschieden“.
4. **S3**, dann **S4** nur, wenn S0 es rechtfertigt.
