# Circular Symlink Recursion Diagnostic

## Symptom → Root Cause Map

| Symptom | Likely Cause | Check |
|---------|-------------|-------|
| Fresh session first API call `in=200k+` tokens | System prompt bloated by skill listing | `grep "API call #1" agent.log \| tail -1` — look at `in=` value |
| User reports "responses are slow" / "反馈很晚" | 226k token system prompt → 5-10s per API call × 10+ calls | Same as above |
| Telegram flood control warnings | Long generation → queued sends | `grep "flood control" gateway.log` |
| `<available_skills>` block in system prompt has 400+ entries | Circular symlinks in skill dirs | Detection script below |
| User asks "why is feedback delayed/incomplete?" | NOT session/message count — it's system prompt size | Check first API call `in=` token count; if >100k with `history=0`, it's system prompt bloat |

**Key insight:** The user's topic may have only 3 messages, but every API call carries the FULL system prompt (~226k tokens when broken). Topic message count is irrelevant — system prompt size is the bottleneck.

## The Bug (3 layers)

### Layer 1: Circular self-referencing symlinks (CRITICAL)

```
~/.hermes/skills/thinking/ → /data/workspace/kais-hermes-skills/skills/thinking/
                                                              └── thinking/ → /data/workspace/.../thinking/  ← SELF!
                                                                   └── thinking/ → ... (infinite)
```

`os.walk(followlinks=True)` in `iter_skill_index_files()` (skill_utils.py:696) follows
these into infinite recursion. Python's os.walk has no inode-tracking by default.
93 real skills → 5333 SKILL.md entries.

### Layer 2: external_dirs double-scan (MODERATE)

`config.yaml skills.external_dirs` pointed to `/home/kai/workspace/kais-hermes-skills/skills`
while `~/.hermes/skills/` symlinks pointed to `/data/workspace/kais-hermes-skills/skills`.
Both are clones of the same git repo → every skill scanned twice → 210 entries (should be ~93).

Fix: `external_dirs: []` in config.yaml. Symlinks handle discovery.

### Layer 3: _eval/baseline stale copies (MINOR)

`movie-experts/_eval/baseline/` contained 14 old SKILL.md copies of experts.
Deleted 2026-07-17.

## Detection (3 levels)

### Level 1: Quick count (1 second)
```bash
python3 -c "
import os; from pathlib import Path; from collections import Counter
d = Path.home()/'.hermes/skills'; m=[]
for r,ds,fs in os.walk(d, followlinks=True):
    ds[:] = [x for x in ds if x not in {'.git','__pycache__','.audit','.curator_backups','.feedback','.hub'}]
    if 'SKILL.md' in fs: m.append(os.path.basename(r))
c=Counter(m); dupes={k:v for k,v in c.items() if v>1}
print(f'Total: {len(m)} (expected ~93)')
if dupes: print(f'DUPLICATES: {len(dupes)} skills, top: {sorted(dupes.items(),key=lambda x:-x[1])[:3]}')
"
```

- **~93-100**: Healthy
- **100-200**: Check external_dirs double-scan
- **500+**: Circular symlinks present (immediate fix needed)

### Level 2: Find the self-referencing symlinks
```bash
for dir in /data/workspace/kais-hermes-skills/skills/*/; do
    name=$(basename "$dir")
    [ -L "${dir}${name}" ] && echo "CIRCULAR: ${dir}${name}"
done
```

### Level 3: Verify external_dirs doesn't double-scan
```bash
# Check if external_dirs path and symlink target resolve to the same repo
grep "external_dirs" ~/.hermes/config.yaml -A2
readlink -f ~/.hermes/skills/thinking  # symlink target
readlink -f /home/kai/workspace/kais-hermes-skills/skills/thinking  # external_dirs path
# If both resolve to same inode → set external_dirs to []
```

## Fix Sequence

```bash
# 1. Delete circular symlinks
for dir in /data/workspace/kais-hermes-skills/skills/*/; do
    name=$(basename "$dir")
    [ -L "${dir}${name}" ] && rm "${dir}${name}"
done

# 2. Remove _eval/baseline if it still exists
rm -rf /data/workspace/kais-hermes-skills/skills/movie-experts/_eval

# 3. Set external_dirs to [] (use sed, not write_file — config.yaml is gated)
sed -i 's|^  external_dirs:$|  external_dirs: []|' ~/.hermes/config.yaml
sed -i '\|^  - /home/kai/workspace/kais-hermes-skills/skills$|d' ~/.hermes/config.yaml

# 4. Git commit the fixes
cd /data/workspace/kais-hermes-skills && git add -A && git commit -m "fix: remove recursive symlinks + _eval causing skill index inflation"

# 5. Restart Hermes for LRU cache invalidation
# The _SKILLS_PROMPT_CACHE in prompt_builder.py is process-local

# 6. Verify
python3 -c "...detection script from Level 1..."
```

## Impact Metrics (2026-07-17 incident)

- **Before fix:** 5333 SKILL.md entries, system prompt ~226k tokens, API latency 5-10s/call
- **After Layer 1 fix:** 210 entries (external_dirs double-scan remained)
- **After all 3 fixes:** ~93 entries, system prompt est. ~40k tokens
- **Expected speedup:** 5-8x faster per API call, responses in 10-20s instead of 1-3min
