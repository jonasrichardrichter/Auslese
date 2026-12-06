# Konzept: Weitere Gruppenarten

Stand 06.12.2026, Code-Stand `a962ad8`. Betrifft `Core/Grouping/Grouper.swift`,
`Core/Model/Models.swift` (`GroupKind`, `PhotoAsset`), `Core/Ranking/Ranker.swift`,
`App/AppModel.swift` (`commit`, `suggestsKeeping`), `UI/Components/Labels.swift` und
`PhotoSources/`.

> **Umgesetzt** (06.12.2026): A0–A3, B und C. Abweichungen vom Konzept, jeweils gemessen mit
> `scripts/measure.sh calibrate`:
> - **Belichtungsreihe** ohne EXIF: ≥ 3 Fotos mit ≤ 2 s Abstand, deren Helligkeit sich jeweils um
>   ≥ 0,05 unterscheidet (18 von 18 richtig). Einstellung „Alle Belichtungen einer Reihe behalten“.
> - **Dokument**: Vision-Dokumenterkennung plus „Gebrauchsfoto“ der Ästhetik-Anfrage (72 von 72
>   gezeichneten Seiten, kein Fehltreffer). Seiten sehen bei 128 px gleich aus, auch verschiedene;
>   deshalb verbinden sich Dokumente nur über gemeinsame Wörter (genaue Texterkennung nur auf
>   Dokumenten, gespeichert nur als Hashes, ab 10 Wörtern; Aufnahmen einer Seite teilen im Median alle
>   Wörter, verschiedene Seiten höchstens 30 %), sonst nur als Beinahe-Kopie. Gebrauchsfotos verketten
>   sich nicht über `Copies`. 21 von 21 Dokumentgruppen richtig.
> - **Fehlaufnahmen** ohne Wegwerf-Prototyp, mit eigener Einstufung „Fehlaufnahme“ statt „Bestes“:
>   leere Bilder (fast schwarz/weiß ohne Kontrast) werden vor dem Gruppieren herausgenommen, weil
>   sich sonst alle Hosentaschenfotos als „Kopien“ verbinden; unscharfe nur als Einzelfotos. 50 von
>   50 gezeichneten gefunden, 0 von 1450 anderen. Kein `SchemaV2`, da noch nicht veröffentlicht.

## Heute

Es gibt drei Arten. Bestimmt werden sie erst *nach* dem Clustern in `Grouper.kind(of:)`:

| Art | Erkennung |
|---|---|
| Serie (`burst`) | alle Fotos haben dieselbe `burstID` |
| Beinahe-Duplikat | alle Paare liegen näher als 0,25 |
| Ähnlich | alles andere |

Die Art ist heute nur ein Etikett: Titel, Symbol und Filter in der Gruppenliste. Ranking,
Vorschlag und Lernen sind für alle Arten gleich. Daraus folgen drei Lücken:

1. **Kopien heißen „Beinahe-Duplikat“.** Gemeint sind über `Grouper.Copies` gefundene Kopien:
   neu importierte, exportierte oder per Messenger zurückgekommene Fotos. Sie bekommen dasselbe
   Etikett wie zwei Aufnahmen im Abstand von einer Sekunde. Dabei ist bei Kopien die Frage eine
   andere („Welche Datei ist das Original?“), und das Löschen ist ohne Risiko.
2. **Bildschirmfotos werden wie Fotos behandelt.** Sie werden mit Augen, Horizont und Lächeln
   bewertet, die Begründungen ergeben dort keinen Sinn. Schwerer wiegt: Der Print wird auf
   128 px berechnet, dort ist kein Text lesbar. Zwei *verschiedene* Chat-Bildschirmfotos
   derselben App sehen darin vermutlich fast gleich aus. In „Ausgewogen“ (Schwelle 0,5,
   10 Minuten) landen sie dann wahrscheinlich in einer Gruppe, und eines wird zum Löschen
   vorgeschlagen. **Das ist nicht gemessen** (`MockSource` zeichnet keine Bildschirmfotos), wäre
   aber ein echtes Risiko, Inhalte zu verlieren. Es wird deshalb zuerst geprüft (Schritt A0).
3. **Serien ohne `burstID` sind „Ähnlich“.** Gemeint ist Serienbild an Kameras und die meisten
   Drittanbieter-Apps. Für den Kamera-Import (1.1) wird das zur Regel, nicht zur Ausnahme.

## Grundidee

Eine Art beschreibt nicht nur, *wie* eine Gruppe gefunden wird, sondern auch, *was darin
entscheidet*. `GroupKind` bekommt dazu in `Core/` zwei Eigenschaften:

- `signals: Set<Signal>?`: Welche Signale zählen (`nil` = alle). `Ranker.rank` setzt die
  Gewichte der übrigen auf 0 und nennt sie nicht als Begründung.
- `teaches: Bool`: Ob die Gruppe ins Lernen eingeht (`AppModel.commit` filtert die Beispiele
  und `preferences.learn`). Ob jemand eine Kopie oder ein Bildschirmfoto behält, sagt nichts über
  seinen Foto-Geschmack. Ohne diesen Filter würde es die Gewichte verfälschen.

Titel und Symbol bleiben in `Labels.swift`. Neue Fälle kommen ans Ende von `GroupKind`. Der
gespeicherte Filter (`AppSettings.groupKind`, ein String) bleibt dadurch gültig, und das Menü
in `GroupList` zeigt neue Arten von selbst.

## Die Arten

| Art | Erkennung | Was entscheidet | Vorschlag | Lernt | Symbol | Stufe |
|---|---|---|---|---|---|---|
| **Serie** (erweitert) | gleiche `burstID` **oder** ≥ 3 Fotos mit je ≤ 1 s Abstand | alle Signale | Bestes behalten | ja | `square.stack.3d.down.right` | A |
| Beinahe-Duplikat | alle Paare < 0,25 | alle Signale | Bestes behalten | ja | `square.on.square` | – |
| Ähnlich | Rest | alle Signale | Bestes behalten | ja | `clock` | – |
| **Kopie** (neu) | alle Paare < 0,25 **und** (gleiche Aufnahmezeit **oder** > 1 h auseinander) | Auflösung, Schärfe, Favorit | Bestes (= Original) behalten | nein | `doc.on.doc` | A |
| **Bildschirmfoto** (neu) | nur Bildschirmfotos untereinander | Neuestes, Favorit | Neuestes behalten | nein | `camera.viewfinder` | A |
| **Fehlaufnahmen** (neu) | einzelne Fotos unter harten Grenzen, gesammelt je Tag | – | alle löschen, nie Favoriten oder bearbeitete | eigene Schwelle | `photo.badge.exclamationmark` | B |
| **Dokument** (neu) | Vision-Dokumenterkennung | Schärfe, Licht & Farbe, Technik | Bestes behalten | nein | `doc.text.viewfinder` | C |
| **Belichtungsreihe** (neu) | EXIF-Belichtungskorrektur steigt in ≤ 2 s | – | alle behalten oder Bestes | nein | `plusminus.circle` | C (mit 1.1) |

Reihenfolge in `kind(of:)`: Bildschirmfoto → Serie → Kopie → Beinahe-Duplikat → Ähnlich. Eine
gemischte Gruppe, etwa eine Serie plus eine Kopie eines Bildes daraus, behält die Art, die zuerst
passt.

`camera.viewfinder` ist in Fotos das Symbol für Bildschirmfotos. Das Konzept zu Lernen und
Begründungen gibt es deshalb bei der Ästhetik ab (`photo.artframe`). Alle Symbole sind auf
macOS 27 geprüft.

## Stufe A: ohne Neu-Analyse

**A0 – Bildschirmfotos zuerst absichern.** `PhotoAsset` bekommt `var isScreenshot = false`. Der
Standardwert lässt Fixtures, `MockSource` und `PreviewSource` unverändert. `PhotosLibrarySource`
füllt das Feld aus `mediaSubtypes.contains(.photoScreenshot)`. Im Cluster-Lauf gilt dann:
Bildschirmfotos verbinden sich nur mit Bildschirmfotos, und das nur unter 0,25 und innerhalb von
2 Minuten. Diese Regel steht neben der Personen-Regel und ist eine Zeile.
Über `Copies` darf ein Bildschirmfoto *eines Fotos* weiter zu seinem Original finden. Die Gruppe
wird dann zur Kopie, und das Original mit der höheren Auflösung bleibt.
Messung vorher: `MockSource` zeichnet Bildschirmfotos (gleiches Layout, anderer „Text“ aus
Balken). Die Kalibrierung zeigt, ab welchem Abstand verschiedene Inhalte zusammenfallen.

**A1 – Serie ohne `burstID`.** In `kind(of:)`: Wenn die Gruppe mindestens 3 Fotos hat und alle
aufeinanderfolgenden Abstände ≤ 1 s sind, ist sie eine Serie. Das Clustern ändert sich nicht:
Solche Fotos verbindet `sameMoment` (≤ 2 s, +0,15 Spielraum) schon heute.

**A2 – Kopie.** In `kind(of:)` kommt die Zeitbedingung zur Beinahe-Duplikat-Prüfung hinzu.
„Gleiche Aufnahmezeit“ ist ein starkes Zeichen, weil exportierte Kopien die EXIF-Zeit behalten,
zwei echte Aufnahmen aber nie auf die Sekundenbruchteile gleich sind. Ranking nur über
Auflösung, Schärfe (Kompression) und Favorit. Die Begründung lautet dann „Höhere Auflösung“ statt
„Schärferes Gesicht“.

**A3 – Bildschirmfoto als eigene Art.** Für „Neuestes“ kommt ein Signal `recency` ans Ende von
`Signal`: Aufnahmezeit, `scale` 60 s, Prior 0. Bei Fotos ändert sich mit Prior 0 zunächst nichts.
Das Lernen kann aber entdecken, ob jemand in Serien eher das spätere Bild behält. Gespeicherte
Gewichte bekommen den Prior von selbst (`Store.preferences()` füllt neue Signale auf), alte
Beispiele lesen 0 (`[safe:]`).

**Für A0 bis A3 zu ändern:** `Models.swift` (`GroupKind`-Fälle, `signals`, `teaches`,
`isScreenshot`), `Grouper.swift` (Regel, `kind(of:)`), `Ranker.swift` (`recency`, Maske),
`AppModel.commit` (nur `teaches`), `Labels.swift` (Titel, Symbole, `recency`-Texte),
`Localizable.xcstrings` (`group.kind.copy`, `group.kind.screenshot`, `signal.recency`,
`reason.newer`, `reason.older`; jeweils en/de/fr/es), `PhotosLibrarySource`, `MockSource` (Kopien
mit gleicher Zeit und halber Größe, Bildschirmfotos), `PreviewSource` (eine Gruppe je neuer Art
für die Vorschauen). Tests: `GrouperTests` (Regel und Arten), `RankerTests` (Maske, Reihenfolge
von `Signal` mit `recency`), `CalibrationTests` (Treffer je Art). Kein Schema-Wechsel, kein
`Analyzer.version`-Bump.

## Stufe B: Fehlaufnahmen

Die Art mit dem größten Nutzen (Hosentaschenfotos, schwarze Bilder, verwackelte Einzelbilder)
und dem größten Eingriff. Sie bricht drei Annahmen von heute:

- Eine Gruppe hat ≥ 2 ähnliche Fotos: Hier sind es unverbundene Einzelfotos, gesammelt je Tag
  („3 Fehlaufnahmen am 4. Dez.“). `rankedGroups` braucht dafür einen eigenen Weg für die
  Einzelfotos, die heute verworfen werden (`count > 1`).
- Das erste Foto bleibt immer (`suggestsKeeping`): Hier wird jedes Foto einzeln beurteilt.
- Begründungen sind Vergleiche: Hier sind sie absolut, z. B. „Fast schwarz“, „Durchgehend
  unscharf“, „Linse verdeckt“.

Schutz: nie Favoriten, nie bearbeitete Fotos, keine Fotos mit Gesichtern. Die Grenzen sind
bewusst hart und werden auf `MockSource` mit gezeichneten Fehlaufnahmen kalibriert. Behält jemand
eine vorgeschlagene Fehlaufnahme, wird die Grenze strenger. Das funktioniert wie
`groupingBias`, braucht aber ein neues Feld in `LearnedProfile`, also ein `SchemaV2` mit leichter
Migration.

Vor dem Bau ein Wegwerf-Prototyp: Wie fühlt sich eine Sammelgruppe in der Review-Ansicht an,
wenn es kein „Bestes“ gibt?

## Stufe C: mit anderen Änderungen bündeln

- **Dokument** braucht einen zusätzlichen Vision-Request in `Analyzer` und damit einen
  `Analyzer.version`-Bump, also einen Neu-Scan der ganzen Mediathek. Erst bauen, wenn ohnehin
  ein Analyse-Wechsel ansteht.
- **Belichtungsreihe** braucht EXIF-Daten, die `PhotoAsset` nicht hat. Sie gehört zum
  `CameraSource` in 1.1, wo die Dateien sowieso gelesen werden.

## Reihenfolge

1. **A0** (Absicherung, vorher messen): eigener Commit `fix(grouping): …`, weil er ein
   bestehendes Risiko schließt.
2. **A1–A3**: `feat(grouping): …`, je Art ein Commit.
3. **B** nach dem Prototyp, **C** mit Analyse-Wechsel bzw. 1.1.

Bewusst nicht: Gruppen nach Ort oder Tag für Fotobücher. Das ist der „Daily/Sight“-Modus aus der
Roadmap (2.0, Urlaubsmodus), dort geht es ums Auswählen, nicht ums Aussortieren.
