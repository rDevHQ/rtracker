# ProTracker period table provenance

rTracker’s 576 pitch values match the original ProTracker 2.3A and 2.3D releases. The numbers can reasonably be treated as compatibility data for a GPLv3 release of rTracker’s Swift implementation. This finding covers the numeric table in `PeriodTable.swift`.

## What matches

| Reference | Comparison |
| --- | --- |
| rTracker Git history | `PeriodTable.swift` entered the branch in `8d6399f`. The available checkpoint `eb930cf` already contains the same file. The comment cites ProTracker 2.3D and leaves the immediate source unspecified. |
| [ProTracker 2.3A release archive](https://modland.com/pub/software/trackers/Amiga/Protracker/Protracker%20v2.3a.lha) | All 576 values match both bundled replay sources, `PT-Play.s` and `PT-CIAPlay.s`, and the `PT2.3A` executable at file offset `0x15812`. The executable stores each 36-value row as big-endian 16-bit integers followed by a zero. The bundled `PT.FileFormat.txt` also documents the 36 zero-finetune periods. |
| [ProTracker 2.3D release archive](https://modland.com/pub/software/trackers/Amiga/Protracker/Protracker%20v2.3d%20by%20Detron.lha) · [Scene.org archive](https://files.scene.org/view/resources/music/trackers/protracker_v2.3d.zip) | The same executable layout and all 576 values appear in `PT2.3D` at file offset `0x15312`. The two archived executables match byte for byte. `PT2.3D.doc` identifies Crayon’s 2.3A as the base for Detron’s changes. The ZIP also includes two 2.3A playroutine sources. |
| [8bitbubsy’s pt2-clone](https://github.com/8bitbubsy/pt2-clone/blob/00f6b30365cc0885900e4efdfc7f1c770c2ec144/src/pt2_tables.c#L101-L192) | All 576 pitch values match. The clone also stores zero row terminators and 15 extra words for emulating an out-of-bounds read. Those entries are absent from rTracker’s table. |

These matches establish the lineage of the numbers. The Git record leaves open which copy was consulted when rTracker was written.

## GPLv3 implications

- The numbers are keyed by finetune and chromatic note and reproduce the pitch behavior of existing modules. That functional role is the basis for using the values in a Swift implementation distributed under GPLv3. Article 1(2) of the EU Software Directive excludes the ideas and principles underlying a program and its interfaces from software copyright protection. [Directive 2009/24/EC, Article 1](https://eur-lex.europa.eu/legal-content/EN/ALL/?uri=CELEX%3A32009L0024)
- The 2.3A release readme describes ProTracker as public domain and also limits charges for distributing the program to disk and service costs. The 2.3D archive includes the public-domain statement in `PT.Help`. The compatibility-data assessment does not rely on treating these historical notices as permission to distribute the original program or replay routine under GPLv3. [2.3A release readme](https://github.com/cmatsuoka/tracker-history/blob/master/reference/amiga/protracker/PT2.3.ReadMe%21) · [2.3D release archive](https://modland.com/pub/software/trackers/Amiga/Protracker/Protracker%20v2.3d%20by%20Detron.lha)
- If the Swift implementation incorporates code from pt2-clone, BSD-3-Clause is GPL-compatible. Keep Olav Sørensen’s copyright notice, license conditions, and disclaimer with source distributions and in the documentation or materials accompanying binaries. [Pinned pt2-clone source license](https://github.com/8bitbubsy/pt2-clone/blob/00f6b30365cc0885900e4efdfc7f1c770c2ec144/src/LICENSE.txt) · [GNU’s license list](https://www.gnu.org/licenses/license-list.en.html#ModifiedBSD)
