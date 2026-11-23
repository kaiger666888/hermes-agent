#!/usr/bin/env python3
"""ZCode credentials.json 取证解密器。

解密 ~/.zcode/v2/credentials.json 的 enc:v1:* 条目并检查 JWT 出身/时效。
用途：诊断「App 连不上 coding plan 而 CLI 正常」类问题（token 长期未刷新/被风控静默拦截）。
依赖：cryptography（pip install cryptography，系统 python3 通常已有）

用法：
    python3 zcode-cred-decrypt.py           # 人读格式
    python3 zcode-cred-decrypt.py --json    # 机器格式

判读：iat 距今 >30 天且无 exp/refresh_token → token 大概率已被服务端风控
静默拦截（getCustomerInfo 会回 200+空body 而非 401）。修复：
    zcode login bigmodel --no-browser   # device-flow，无需 zcode:// 回调
"""
import argparse
import base64
import getpass
import hashlib
import json
import os
import sys
import time

PREFIX = "enc:v1:"
CRED_PATH = "~/.zcode/v2/credentials.json"


def derive_key() -> bytes:
    """与 asar 源码一致：sha256(fallback_secret)；ZCODE_CREDENTIAL_SECRET 可覆盖。"""
    secret = os.environ.get("ZCODE_CREDENTIAL_SECRET")
    if secret:
        material = secret
    else:
        material = (
            f"zcode-credential-fallback:{sys.platform}:"
            f"{os.path.expanduser('~')}:{getpass.getuser()}"
        )
    return hashlib.sha256(material.encode()).digest()


def decrypt_value(key: bytes, v: str) -> str:
    if not v.startswith(PREFIX):
        return v  # 明文条目
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM

    iv_s, tag_s, ct_s = v[len(PREFIX):].split(".")
    b64 = lambda s: base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))
    return AESGCM(key).decrypt(b64(iv_s), b64(ct_s) + b64(tag_s), b"").decode()


def jwt_claims(token: str):
    if not token.startswith("eyJ"):
        return None
    try:
        p = token.split(".")[1]
        return json.loads(base64.urlsafe_b64decode(p + "=" * (-len(p) % 4)))
    except Exception:
        return None


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args()

    path = os.path.expanduser(CRED_PATH)
    if not os.path.exists(path):
        print(f"not found: {path}")
        sys.exit(1)
    cred = json.load(open(path))
    key = derive_key()
    now = int(time.time())
    out = {}

    for name, v in cred.items():
        try:
            plain = decrypt_value(key, v)
        except Exception as e:
            out[name] = {"error": f"{type(e).__name__}: {e}"}
            continue
        entry = {"encrypted": v.startswith(PREFIX)}
        claims = jwt_claims(plain)
        if claims is not None:
            entry["jwt"] = {k: claims[k] for k in claims if k != "jti"}
            iat, exp = claims.get("iat"), claims.get("exp")
            if iat:
                entry["issued_at"] = time.strftime("%Y-%m-%d %H:%M", time.localtime(iat))
                entry["age_days"] = (now - iat) // 86400
            if exp:
                entry["expired"] = exp <= now
                entry["expires_at"] = time.strftime("%Y-%m-%d %H:%M", time.localtime(exp))
            else:
                entry["has_exp"] = False
        else:
            entry["preview"] = plain[:40] + "..."
        out[name] = entry

    if args.json:
        print(json.dumps(out, ensure_ascii=False, indent=2))
    else:
        for name, e in out.items():
            print(f"== {name}")
            for k, v in e.items():
                print(f"   {k}: {v}")
        print()
        print("判读：身份 token 无 exp 属正常；iat 距今 >30 天且无 refresh_token")
        print("→ 大概率被服务端风控静默拦截（200+空body，非401）。")
        print("修复：zcode login bigmodel --no-browser（device-flow，无需 zcode:// 回调）")


if __name__ == "__main__":
    main()
