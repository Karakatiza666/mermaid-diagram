# Changelog

## 0.1.1 - 2026-12-29

- Builds with Roc `nightly-2026-12-28-23ebd0a`, where a function cannot use a `var` from outside of it. That nightly is the pin. `nightly-2026-12-16-0107675` also builds the package, with a warning about the pin.
- Uses the `mermaid` package of roc-graph-layout 0.6.0.
- The API is the same. The drawings of all charts in `tests/charts` are the same.

## 0.1.0 - 2026-12-28

The first release.

- `Diagram.svg`: Mermaid text to the text of an SVG file. `Diagram.draw`: the same drawing as a tree.
- `Diagram.locate` and `Diagram.theme_names`.
- Bar and line charts (`xychart`), pie charts (`pie`), Gantt charts (`gantt`) and timelines (`timeline`), drawn by this package.
- Flowcharts and sequence, entity relationship, class and state diagrams, with the `mermaid` package of roc-graph-layout 0.5.0.
- Colors that a page sets with CSS custom properties, with eight colors for series.
