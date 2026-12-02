import json
import os
import plistlib
import sys

ROOT = r"C:\Users\冉润东\Documents\deepseek-harness\default-workspace\EHXToolbox-iOS"
problems = []

# 1. Info.plist
plist_path = os.path.join(ROOT, "Resources", "Info.plist")
with open(plist_path, "rb") as f:
    plist = plistlib.load(f)
print("Info.plist OK, keys:", len(plist))
for must in [
    "CFBundleDisplayName", "CFBundleIdentifier", "CFBundleShortVersionString",
    "CFBundleVersion", "UILaunchScreen", "NSAppTransportSecurity",
    "UISupportedInterfaceOrientations", "UIApplicationSceneManifest",
]:
    if must not in plist:
        problems.append(f"Info.plist 缺少 {must}")
print("  displayName:", plist.get("CFBundleDisplayName"))
print("  ATS:", plist.get("NSAppTransportSecurity"))
print("  orientations:", plist.get("UISupportedInterfaceOrientations"))

# 2. JSON 资源
for dirpath, _, files in os.walk(os.path.join(ROOT, "Resources")):
    for name in files:
        if name.endswith(".json"):
            p = os.path.join(dirpath, name)
            try:
                with open(p, "r", encoding="utf-8") as f:
                    json.load(f)
                print("JSON OK:", os.path.relpath(p, ROOT))
            except Exception as e:
                problems.append(f"JSON 解析失败 {p}: {e}")

# 3. YAML
try:
    import yaml
    for rel in ["project.yml", os.path.join(".github", "workflows", "build-ipa.yml")]:
        p = os.path.join(ROOT, rel)
        with open(p, "r", encoding="utf-8") as f:
            data = yaml.safe_load(f)
        print("YAML OK:", rel, "->", list(data.keys()) if isinstance(data, dict) else type(data))
except ImportError:
    print("YAML: pyyaml 未安装，跳过语法校验")

# 4. 编码 / 换行检查
check_ext = (".swift", ".yml", ".yaml", ".sh", ".plist", ".json", ".md")
for dirpath, dirnames, files in os.walk(ROOT):
    dirnames[:] = [d for d in dirnames if d not in ("build", "Payload", "__pycache__")]
    for name in files:
        if not name.endswith(check_ext):
            continue
        p = os.path.join(dirpath, name)
        raw = open(p, "rb").read()
        if raw.startswith(b"\xef\xbb\xbf"):
            problems.append(f"BOM: {os.path.relpath(p, ROOT)}")
            continue
        if b"\r\n" in raw:
            problems.append(f"CRLF: {os.path.relpath(p, ROOT)}")
        try:
            raw.decode("utf-8")
        except UnicodeDecodeError:
            problems.append(f"非 UTF-8: {os.path.relpath(p, ROOT)}")

# 5. Swift 括号平衡的粗略检查
for name in os.listdir(os.path.join(ROOT, "Sources")):
    if not name.endswith(".swift"):
        continue
    src = open(os.path.join(ROOT, "Sources", name), encoding="utf-8").read()
    ob, cb = src.count("{"), src.count("}")
    op, cp = src.count("("), src.count(")")
    status = "OK" if (ob == cb and op == cp) else f"括号不平衡 {{={ob} }}={cb} (={op} )={cp}"
    print(f"Swift {name}: {status}")
    if ob != cb or op != cp:
        problems.append(f"{name} {status}")

print()
if problems:
    print("=== 问题 ===")
    for p in problems:
        print(" -", p)
    sys.exit(1)
print("全部校验通过")
