# Canvas Sync Integration (kais-movie-pipeline ↔ kais-aigc-platform)

## Service Topology

| Port | Service | Status |
|------|---------|--------|
| **10588** | kais-aigc-platform Node.js (`tsx src/app.ts`) | ✅ Current |
| 8000 | Docker container `kais-core-backend` | ⚠️ Stale, should be stopped |
| 3001 | Vite dev server (infinite-canvas frontend, `vite.config.ts server.port`) | ✅ Dev only |
| 8002 | gold-team GPU scheduler | ✅ Healthy |

## Integration Chain

```
Python pipeline (canvas_sync.py)
  ├─ CanvasClient → KAIS_CANVAS_URL=http://127.0.0.1:10588
  │   └─ POST /api/canvas/v2/save-v2 → saves FlowGraph
  │   └─ POST /api/canvas/v2/load-v2 → loads FlowGraph
  ├─ _ensure_project_exists() → auto-creates o_project record
  └─ Asset Registry: POST /api/v1/assets-registry (11 types)
```

## Node Type Mapping (_PHASE_TYPE_MAP)

| Phase | Canvas Type | Asset Type | React Flow Component |
|-------|------------|------------|---------------------|
| p01 hook_topic | script | topic | ScriptNode |
| p02 outline | script | outline | ScriptNode |
| p03 script_audit | script | script_phase | ScriptNode |
| p04 character_design | asset | character | AssetNode |
| p05 pain_discovery | script | script_phase | ScriptNode |
| p06 spatio_temporal | script | script_phase | ScriptNode |
| p07 scene_generation | asset | scene | AssetNode |
| p08 scene_selection | asset | scene | AssetNode |
| p09 shot_breakdown | storyboard | storyboard | StoryboardNode |
| p10 voice | audio | voice | AudioNode |
| p10b rapid_preview | video | clip | VideoNode |
| p11 video_render | video | video | VideoNode |
| p12 composition | video | clip | VideoNode |
| p13 delivery | script | delivery | ScriptNode |

## Canvas Frontend nodeTypes (FlowCanvas.tsx)

```typescript
const nodeTypes = {
  default: FallbackNodeComponent,
  script: ScriptNodeComponent,
  asset: AssetNodeComponent,
  storyboard: StoryboardNodeComponent,
  video: VideoNodeComponent,
  audio: AudioNodeComponent,
  zone: ZoneNodeComponent,
}
```

## Asset Registry Types (API enum)

`character | scene | prop | clip | voice | video | storyboard | script_phase | outline | topic | delivery`

## Key Files

- `plugins/kais_aigc/canvas_sync.py` — CanvasSyncSubscriber + register_canvas_sync()
- `plugins/kais_aigc/canvas.py` — CanvasClient (HTTP API v2)
- `plugins/kais_aigc/canvas_graph.py` — Pure FlowGraph mutation functions
- `kais-aigc-platform/scripts/agent-sync.js` — Node.js asset sync (port fixed 8000→10588)
- `kais-aigc-platform/src/lib/canvasRelationalStore.ts` — **Relational storage layer** (2026-07-05, replaces canvasEventStore)

## Storage Architecture (2026-07-05)

Canvas backend uses **relational tables** (not event-sourcing):

| Table | Purpose |
|-------|---------|
| `canvas_nodes` | Each node = one row (PK: id + project_id + episodes_id) |
| `canvas_links` | Each link = one row |
| `canvas_branches` | Branch metadata |
| `canvas_variant_groups` | Variant group definitions |
| `canvas_graph_meta` | Per-project meta + last_event_id counter |

V1 (`/api/canvas/load+save`) and V2 (`/api/canvas/v2/load-v2+save-v2`) both read/write
these tables. V1 does format mapping. No more V1/V2 data split.

Deprecated: `kv_canvasEvent`, `canvasEventStore.ts`, `canvasReducer.ts`, `o_agentWorkData` snapshot.
See `kais-aigc-platform/references/canvas-relational-storage.md` for full details.
