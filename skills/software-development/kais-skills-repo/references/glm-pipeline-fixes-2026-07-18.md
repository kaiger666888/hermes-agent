# GLM Structured Output Recovery + Delegate Timeout + P07 Bypass (2026-07-18)

Session: ep-comedy-animal-001 (柯尔鸭面试官, 30s landscape comedy). Three code fixes + two workflow patterns.

## Fix 1: GLM Heterogeneous List Recovery in `parse_delegate_output`

**File:** `pipeline/structured_output.py` (~line 266)

**Problem:** GLM-5.2 returns a heterogeneous JSON list mixing string arrays, number arrays, and the actual dict (at ANY position, not just `[0]`):
```json
[["反转", "柯尔鸭习性"], [0.82], {"topic_kernel": {...}, "hook_design": {...}}]
```

**Root cause:** `json_repair_loads` (Strategy 1) returns the first JSON value — often a list — and short-circuits before Strategy 2 (fenced blocks, which only returns dicts).

**Fix (2 layers):**
1. `extract_json` Strategy 1: if `json_repair_loads` returns a list, DON'T return — fall through to Strategy 2.
2. `parse_delegate_output`: scan ALL items (not just `data[0]`) for first dict with schema keys. Merge additional schema-keyed dicts (first-wins).

## Fix 2: Chinese Role Enum Normalization in P04

**File:** `pipeline/phases/p04_character_design.py` (~line 301)

**Problem:** GLM returns `"主角 — 面试者"` or `"伪前提载体 / 坍塌扳机"` instead of `protagonist`/`antagonist`/`supporting`/`extra`.

**Fix:** Three-tier: exact match (`主角→protagonist`) → prefix match → position fallback (idx 0 = protagonist).

## Fix 3: `KAIS_DELEGATE_TIMEOUT` Environment Variable

**File:** `pipeline/runner.py` (~line 484)

```python
max_delegate_exec_time: int = int(os.environ.get("KAIS_DELEGATE_TIMEOUT", "300"))
```

P07/P10 need 600s. Set `export KAIS_DELEGATE_TIMEOUT=600`.

## Pattern: P07 Manual Scene Image Bypass

When subagent times out, generate scene images manually:
1. Parallel dreamina submit: `dreamina text2image --prompt="..." --model_version=5.0 --resolution_type=2k --ratio=16:9 > S01.json &`
2. Poll + download: `dreamina query_result --submit_id=...` → curl image_url
3. Write `scene-images.json` + `style-vector.json` + `color-intent.json` to `.pipeline-assets/`
4. Fix checkpoint: mark P07 completed, resume from P08

## Pattern: Skip TTS for Visual-Only Videos

1. Write empty `voice-timeline.json` with `voice_clips: []`
2. Fix checkpoint marking P10/P10b/P10c completed
3. Resume from P11

## Checkpoint Resume Debugging

If runner starts from idx=0 despite checkpoint: `_compute_start_index` needs `checkpoint.get("result", {}).get("phase")`. Fix `.pipeline-state.json`: set `phases[p01]='completed'` (string) and `current_phase_id='p02_outline'` (point to completed phase).
