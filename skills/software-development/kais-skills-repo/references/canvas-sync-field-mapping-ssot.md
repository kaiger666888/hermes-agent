# Canvas Sync Field-Mapping SSOT

> Created 2026-07-08. Resolves the "three maps drift" problem where canvas_sync.py,
> import-from-dir.ts, and canvasAssetSchema.ts each had manually-maintained enum
> mapping tables that fell out of sync.

## Problem (Pre-SSOT)

Field mappings existed in **three places**, all hand-maintained:

| Location | File | Format |
|----------|------|--------|
| Backend | `canvas_sync.py` L145-459 | Python dicts (`_CAMERA_MOVEMENT_MAP`, `_SNAKE_CAMEL`, etc.) |
| Frontend | `import-from-dir.ts` L598-643 | TypeScript `SCHEMA_ALIASES` + `ENUM_NORMALIZERS` |
| Frontend | `canvasAssetSchema.ts` L27-96 | zod per-type schemas with optional fields |

5 classes of bugs resulted:
1. **6 Phases had zero mapping branches** (P05/P08/P12/P13/P14 + parts of P02/P03)
2. **Enum tables incomplete** — `_translate_enum()` silently returns `default` on miss
3. **Three tables drift** — adding an enum value in Python didn't propagate to TypeScript
4. **Frontend snake_case vs camelCase confusion** — zod schema expects `camera_movement` but StructuredFieldPanel reads `cameraMovement`
5. **`_PHASE_OUTPUT_MAP` is a whitelist** — unregistered output keys are silently dropped

## Solution: Single-Source YAML

**Truth file:** `/data/workspace/kais-aigc-platform/schema/pipeline-field-map.yaml`

Defines ALL field mappings for ALL 14 phases in one YAML file:
- 11 global enum maps (camera_movement, framing, composition, pacing, timeline, axis_line, hook_type, mcmahon_arc, audio_type, emotion, murch_grade)
- Per-phase field definitions (~110 total) with python_key, canvas_key, zod_type, enum ref, transform, required flag

**Generator:** `schema/generate_mappings.py` reads YAML → emits 3 files to `schema/generated/`:
- `canvas_sync_mappings.py` (Python, imported by canvas_sync.py via `importlib.util`)
- `frontend-enum-normalizers.ts` (TypeScript, imported by import-from-dir.ts)
- `frontend-zod-extensions.ts` (TypeScript, imported by canvasAssetSchema.ts)

**Adding a new field = 1 YAML edit + 1 generator run:**
```bash
cd /data/workspace/kais-aigc-platform && python3 schema/generate_mappings.py
```

## How the Sync Pipeline Works (End-to-End)

```
Expert JSON output
    ↓ (delegate_task result)
Phase module → asset_bus_write
    ↓
runner.py → on_phase_complete(episode_id, phase_id, result)
    ↓
CanvasSyncSubscriber.on_phase_complete() [canvas_sync.py L716-886]
    ├── 1. load_canvas() → normalize_loaded_graph()
    ├── 2. ensure_zone_node() + ensure_zone_chain()
    ├── 3. _build_phase_node() → upsert summary node
    ├── 4. _extract_artifacts() → passthrough ALL fields from result.outputs
    │      (NOT whitelist — copies entire artifact dict to node.data)
    ├── 5. _build_artifact_node() → passthrough again + _apply_schema_mappings()
    │      └── translates: camera_movement "缓慢推进" → cameraMovement "zoom_in"
    ├── 6. _add_reference_links() → cross-phase dependency edges
    └── 7. sanitize_v2_graph() → save_canvas() → POST /api/canvas/v2/save-v2
```

### Key Design: Double Passthrough

Fields are NOT extracted by whitelist. They pass through twice:
1. `_extract_artifacts()` L1838-1858: copies ALL keys from artifact dict (except id/name/label/title)
2. `_build_artifact_node()` L2107-2111: copies ALL keys from artifact dict to `data` dict

Then `_apply_schema_mappings()` ADDS translated camelCase fields alongside the originals. The frontend reads camelCase; the original snake_case stays in node.data as backup.

### Failure Modes

| Error | Symptom | Cause |
|-------|---------|-------|
| HTTP 400 `storyboard requires duration_sec > 0` | Pipeline crashes after phase | Expert output missing required zod field |
| HTTP 400 `script node requires description` | Pipeline crashes | description is None/undefined in artifact |
| Silent enum fallback | `cameraMovement: "static"` when expert said "摇臂上升" | Enum not in `_CAMERA_MOVEMENT_MAP` (pre-SSOT) |
| Field shows "未设置" on canvas | Node exists but structured panel empty | No mapping branch for that phase (pre-SSOT) |

### Failure Handling Strategy

- **CanvasClientError (HTTP 4xx):** Pipeline STOPS. Kai's rule: don't mask data problems.
- **ConnectError/Timeout:** Degrade-tolerant (pipeline continues). Error logged to `sync-errors.jsonl`.
- **write_manifest ValueError (missing required params):** Pipeline STOPS. `_validate_node_params()` checks per-type required fields.

## Manifest System (Parallel to Canvas Sync)

Two layers of asset documentation:

| Layer | File | Purpose |
|-------|------|---------|
| Topology | `/oss/{project_id}/p{NN}/manifest.json` | Structured nodes + edges for canvas consumption |
| Log | `workdir/.pipeline-assets/asset-manifest.jsonl` | Append-only file creation log for audit |

`write_manifest()` in `_manifest.py` validates each node against `MANIFEST_PARAM_SCHEMA`:
- `video`: requires `{shot_id, engine, duration_sec, resolution}`
- `audio`: requires `{shot_id, engine, duration_sec}`
- `storyboard`: requires `{shot_id, shot_type, duration_sec}`
- `asset`: requires `{label}`
- `script`: requires `{label}`

## Two Activation Paths

| Path | Trigger | Entry Point |
|------|---------|-------------|
| CLI | `python -m pipeline.runner --canvas-url ... --canvas-project-id N` | `register_canvas_sync()` → `cfg.on_phase_complete` |
| Agent | Hermes agent manually runs phase / `auto_canvas_sync()` from env vars | `sync_phase_result()` or `_canvas_helper.py:auto_canvas_sync()` |

Agent path activates when `KAIS_CANVAS_URL` + `KAIS_CANVAS_PROJECT_ID` + `KAIS_CANVAS_EPISODES_ID` are set, even without runner.py.

## Test Verification

```bash
# SSOT tests (29 tests, <1s)
cd /data/workspace/kais-aigc-platform && python3 -m pytest schema/test_field_map.py -v

# Pipeline regression (core, <1s)
cd /data/workspace/kais-hermes-skills && python3 -m pytest \
  skills/kais-movie-pipeline/tests/test_p01_p02_p03.py \
  skills/kais-movie-pipeline/tests/test_p03_unit.py \
  skills/kais-movie-pipeline/tests/test_p09_unit.py \
  skills/kais-movie-pipeline/tests/test_prompt_standards.py \
  skills/kais-movie-pipeline/tests/test_runner.py -q
```

## Key Files

| File | Lines | Role |
|------|-------|------|
| `schema/pipeline-field-map.yaml` | ~300 | **SSOT** — only editable file |
| `schema/generate_mappings.py` | ~300 | Code generator |
| `schema/generated/canvas_sync_mappings.py` | ~400 | Generated Python mappings |
| `schema/generated/frontend-enum-normalizers.ts` | ~120 | Generated TS enum maps |
| `schema/generated/frontend-zod-extensions.ts` | ~80 | Generated TS zod extensions |
| `schema/test_field_map.py` | ~300 | 29 validation tests |
| `plugins/kais_aigc/canvas_sync.py` | 2696 | Sync engine (consumer of generated) |
| `pipeline/phases/_manifest.py` | 272 | Manifest writer (parallel system) |
| `pipeline/phases/_canvas_helper.py` | 40 | Auto-canvas-sync from env vars |
