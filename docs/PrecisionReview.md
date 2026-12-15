# Precision review • ClipShadows

Start from 73e2305 (1.3.0 build 4). This cycle uses the engineering brief's weights. Do not compare its totals directly to the [product rubric](ProductExcellence.md). Scores are reviewer judgments, with no credit for feature count.

| Category | Cap | Baseline | Evidence |
| --- | ---: | ---: | --- |
| Workflow and usability | 20 | 16 | Efficient review shortcuts. Missing primary files make the recovery action unreachable. |
| Reliability and correctness | 20 | 15 | Revisions and save-a-copy work. The check before replacement races another writer. |
| Performance and efficiency | 15 | 12 | Fast small searches. Text folding and all filtering occur on the UI thread. |
| Engineering and maintainability | 15 | 12 | Native package, no dependencies, reusable fixtures. Directory failures are treated as empty lists. |
| Visual craftsmanship | 15 | 13 | Good compact editor. Project picker lacks loading and damaged-save detail. |
| Product usefulness | 10 | 8 | Frame retrieval and local exports are established strengths. |
| Accessibility | 5 | 3 | Keyboard navigation and named results verified. Full assistive review pending. |
| **Total** | **100** | **79** | |

### Priorities

1. Protect the check and write as one operation between cooperating writers. Test actual contention and preserve recovery material.
2. Find orphaned previous revisions. Distinguish an inaccessible library from an empty one and recover to a new project.
3. Measure large text searches and avoid blocking editing. Test superseded requests and sustained editing.
4. Check keyboard paths, readable results and recovery actions in light and dark windows.
5. Review a fresh signed installation, replacement and package contents. Retain the existing format and permissions.
