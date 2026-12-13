# Station Reporting Tools

Python utilities for station report generation, Google Maps link resolution, and manager assignment.

## Files

- `station_report.py` — Main reporter: reads station Excel files, resolves Google Maps links, assigns managers, outputs Excel report
- `station_audit.py` — Audit helpers: `classify()`, `read_stations()`, `resolve()` for link validation
- `matcher.py` — Station name/matching logic against manager databases
- `browser_overrides.json` — Overridden Google Places results for specific URLs
- `link_cache.json` — Cache of resolved Google Places links (avoid re-resolving)
- `اقرأني.txt` — Arabic readme/notes

## Usage

```bash
# Full report
python station_report.py

# Active-only mode
python station_report.py --active-only

# With custom input/output paths
python station_report.py --input stations.xlsx --output report.xlsx
```

## Purpose

These tools are **project-independent utilities** for station data management. They have been moved to the `tools/` directory to keep the Flutter app (`lib/`) free of data-processing scripts and avoid distracting Flutter analysis/build outputs.

## Output

Generates Excel reports with station metadata, coordinate validation, manager assignment (automatic/suggested), and coverage statistics.

### Script Details

- `station_report.py` — Generates full station report from Excel input
- `station_audit.py` — Validates and audits existing station data
- `matcher.py` — Matches station names to manager databases
