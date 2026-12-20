### `settings/` Files

* **`foodsettings.xml` (Food settings):** Per-job 3-tier food priorities 
(`<p1>` Priority 1, 
`<p2>` Priority 2, `<p3>` Priority 3)[cite: 10]. 
Safe to edit directly—just use valid XML comments (`<!-- note -->` rather than `-- ... -->`) so the parser doesn't choke.

* **`BD_setting.xml` (Battle Distance defaults):** Baseline `<defaults>` plus per-job distance blocks[cite: 1, 2].
 You must be on that job to save/set its distance; once modified, the updater leaves it alone[cite: 1, 2].

* **`settings.xml` (UI settings):** Your saved addon and UI state (moved out of `data/`)[cite: 2, 3, 5, 10].
