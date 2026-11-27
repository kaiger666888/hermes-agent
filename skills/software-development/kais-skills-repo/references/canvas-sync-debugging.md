# Canvas Sync Debugging Methodology

Debugging "pipeline wrote data but canvas shows nothing" or "structured params missing on nodes".
Developed 2026-07-06 while tracing why P10 voice clips (15 items, full structured params) never
appeared as audio nodes on the canvas despite sync reporting success.

## The 5-Step Investigation Chain

### Step 1: Verify the data exists in pipeline-state

```bash
# Find the episode's pipeline-state
find /data/workspace -name ".pipeline-state.json" | while read f; do
  grep -ql "<episode_keyword>" "$f" && echo "FOUND: $f"
done
```

```python
import json
with open('<path>/.pipeline-state.json') as f:
    data = json.load(f)
p10 = data['phases']['p10_voice']
result = p10['result']
# Pipeline-state wraps result double: {status, completed_at, result: {phase, result: {phase, outputs, gate}}}
# The inner-inner has the actual outputs
inner = result.get('result', result)
outputs = inner.get('outputs', {})
vc = outputs.get('voice_clips', [])
print(f"voice_clips: {len(vc)} items, keys: {list(vc[0].keys()) if vc else 'empty'}")
```

### Step 2: Verify the canvas API is reachable and serving data

```bash
# health endpoint shows all scopes (project+episode combos) with node counts
curl -s "http://localhost:10588/api/canvas/v2/health" | python3 -m json.tool | head -30

# Load canvas data (POST, not GET — both load and load-v2 are POST-only!)
curl -s -X POST "http://localhost:10588/api/canvas/load" \
  -H "Content-Type: application/json" \
  -d '{"projectId":<ID>,"episodesId":1}' | python3 -c "
import json,sys
d=json.load(sys.stdin)
nodes = d.get('data',{}).get('nodes',[])
from collections import Counter
print(f'Nodes: {len(nodes)}, Types: {dict(Counter(n.get(\"type\") for n in nodes))}')
"
```

**Critical:** The frontend uses `/api/canvas/load` (v1, POST) — NOT `/api/canvas/v2/load-v2` (v2).
Both read the same relational tables, but the frontend only calls v1.
Always test with v1 `load` to see what the user sees.

### Step 3: Check which file Python is actually importing

**This is the #1 root cause of "code looks right but behavior is wrong."**

```python
import inspect
from plugins.kais_aigc import canvas_sync
print(inspect.getfile(canvas_sync.CanvasSyncSubscriber.on_phase_complete))
```

If this prints `site-packages/plugins/kais_aigc/canvas_sync.py` instead of
`/data/workspace/kais-hermes-skills/plugins/kais_aigc/canvas_sync.py`, you have **drift**.

**Why this happens:** Hermes has two import paths:
1. `PluginManager._load_directory_module` uses `spec_from_file_location(init_file)` → loads from `hermes-agent/plugins/` symlink → source ✅
2. Python absolute import `from plugins.kais_aigc import canvas_graph` (inside `__init__.py` line 1 and `canvas_sync.py` line 43) → `sys.path` → **site-packages wins** ❌

**Permanent fix (applied 2026-07-06):** site-packages copies replaced with symlinks for kais_aigc, review_gates, pipeline_state:
```bash
SITE="/data/workspace/hermes-agent/.venv/lib/python3.12/site-packages/plugins/kais_aigc"
SOURCE="/data/workspace/kais-hermes-skills/plugins/kais_aigc"
mv "$SITE" "${SITE}.bak.$(date +%s)"
ln -s "$SOURCE" "$SITE"
find "$SOURCE" -name "__pycache__" -type d -exec rm -rf {} +
```
After this fix, editing source is instantly live — no copy step needed.

### Step 4: Trace _extract_artifacts → _build_artifact_node → save_canvas

Run canvas_sync in a controlled Python session with monkey-patches to trace each stage:

```python
# Patch save_canvas to see what graph it receives
original_save = CanvasClient.save_canvas
def patched_save(self, graph):
    nodes = graph.get('nodes', [])
    audio = sum(1 for n in nodes if n.get('type') == 'audio')
    print(f"save_canvas: {len(nodes)} nodes, {audio} audio")
    return original_save(self, graph)
CanvasClient.save_canvas = patched_save

# Patch _extract_artifacts to see what it returns
original_extract = CanvasSyncSubscriber._extract_artifacts
def patched_extract(self, phase_id, result, workdir=""):
    artifacts = original_extract(self, phase_id, result, workdir=workdir)
    print(f"_extract_artifacts: {len(artifacts)} artifacts (result keys: {list(result.keys())})")
    return artifacts
CanvasSyncSubscriber._extract_artifacts = patched_extract
```

### Step 5: Verify structured params in the saved graph

```bash
curl -s -X POST "http://localhost:10588/api/canvas/load" \
  -H "Content-Type: application/json" \
  -d '{"projectId":<ID>,"episodesId":1}' | python3 -c "
import json,sys
d=json.load(sys.stdin)
nodes = d.get('data',{}).get('nodes',[])
for n in nodes:
    if n.get('type') in ('audio','video'):
        nd = n.get('data',{})
        print(f'{n[\"id\"]}: ', end='')
        for k in ['engine','emotion','speaker','duration_sec','cameraMovement','shotType']:
            if k in nd: print(f'{k}={nd[k]}', end=' ')
        print()
"
```

## Known Failure Modes

### 1. site-packages drift (RESOLVED 2026-07-06)
Was the most common failure. Code edited in kais-hermes-skills but site-packages had a stale file copy.
Python absolute imports (`from plugins.kais_aigc import ...`) resolved to site-packages, bypassing the source edits.
**Fix applied:** site-packages directories for `kais_aigc`, `review_gates`, `pipeline_state` replaced with symlinks → source.
If drift recurs (e.g. after `pip install -e .` or hermes update overwrites symlinks), re-create them per Step 3 above.

### 2. Pipeline-state double-nesting
Pipeline-state saves `{phase: {status, completed_at, result: {phase, result: {phase, outputs, gate}}}}`.
The `on_phase_complete` unwrap logic handles `{phase, result: {...}}` but NOT the outer
`{status, completed_at, result: ...}` wrapper. When passing data from pipeline-state to
`sync_phase_result`, extract the innermost `{phase, outputs, gate}` dict first.

### 3. filePath empty → node type downgraded
`_build_artifact_node` line ~2146: if canvas_type is audio/video/asset but filePath is empty,
the node is silently downgraded to `script` type. This is correct behavior (save-v2 rejects
media nodes without filePath), but means audio/video artifacts with no file path will appear
as script nodes — check if `_normalize_media_fields` is correctly mapping `audio_path` → `filePath`.

### 4. save-v2 structured param validation (HTTP 400)
`save-v2.ts` calls `validateGraphNodes()` which enforces per-type schema requirements.
If audio nodes are missing required structured params, the ENTIRE save is rejected with 400.
The error is caught by `on_phase_complete`'s exception handler and the pipeline stops.
Check server logs for `资产节点结构化参数校验失败`.

### 5. Frontend uses v1 load, not v2 load-v2
The infinite-canvas SPA (`data/web/infinite-canvas/assets/*.js`) calls:
- `POST /api/canvas/load` (v1) — NOT `/api/canvas/v2/load-v2`
- `POST /api/canvas/save` (v1)
- `POST /api/canvas/v2/file/read` and `file/write` (file browser only)

Always test canvas visibility via v1 `load` endpoint.

## Required Env Vars for Manual sync_phase_result

```bash
export KAIS_CANVAS_URL=http://localhost:10588
export KAIS_CANVAS_PROJECT_ID=<project_id_from_health>
export KAIS_CANVAS_EPISODES_ID=1
export KAIS_RUN_WORKDIR=<episode_run_dir>  # e.g. /home/kai/runs/ep-cat-worker-v3
```

Or pass explicitly:
```python
sync_phase_result(
    episode_id='ep-xxx',
    phase_id='p10_voice',
    result=<unwrapped_result>,
    base_url='http://localhost:10588',
    project_id=<ID>,
    episodes_id=1,
)
```
