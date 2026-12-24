"""Publish exactly one verified release APK. Never log request/response bodies."""
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
import time
import urllib.parse
import urllib.request

APP = "chat.xiaotai.app"
SHORT = "xiaotaichat-android"
APP_KEY_SHA256 = "4ce2f5abaff5c1ae6841f642466f4acb0ca364d4061884c144dded6fbcee3f41"
API = "https://www.pgyer.com/apiv2/app/"


class Stop(Exception):
    pass


def require(ok, message):
    if not ok:
        raise Stop(message)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def request(url, data=None, headers=None, upload=False):
    req = urllib.request.Request(url, data, headers or {})
    with urllib.request.build_opener(NoRedirect).open(req, timeout=300 if upload else 20) as res:
        if upload:
            require(res.status == 204, "COS 未确认上传，请先在后台核对，勿直接重传")
            return
        return json.loads(res.read(2_000_000))


def api(method, **fields):
    form = urllib.parse.urlencode(dict(_api_key=os.environ["PGYER_API_KEY"], **fields))
    if method == "buildInfo":
        return request(API + method + "?" + form)
    return request(API + method, form.encode())


def success(reply):
    code = int(reply["code"])
    require(code == 0, f"蒲公英业务错误 {code}，请在后台核对状态")
    return reply["data"]


def upload(token, apk):
    endpoint = token["endpoint"]
    require(re.fullmatch(r"https://[a-z0-9.-]+\.myqcloud\.com/?", endpoint),
            "未识别的 COS 上传域名")
    params = token["params"]
    require(token["key"] and token["key"] == params["key"], "上传标识不匹配")
    boundary = secrets.token_hex(24)
    chunks = []
    for field in ("key", "signature", "x-cos-security-token"):
        require(params[field], "COS 参数缺失")
        chunks.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{field}"\r\n\r\n{params[field]}\r\n'.encode())
    chunks.append((f'--{boundary}\r\nContent-Disposition: form-data; name="file"; '
                   'filename="release.apk"\r\nContent-Type: application/vnd.android.package-archive\r\n\r\n').encode())
    chunks.extend([apk.read_bytes(), f"\r\n--{boundary}--\r\n".encode()])
    request(endpoint, b"".join(chunks), {"Content-Type": "multipart/form-data; boundary=" + boundary}, True)


def target(data, mode):
    require(str(data["buildType"]) == "2" and data["buildIdentifier"] == APP
            and data["buildShortcutUrl"] == SHORT and data["buildKey"], "应用、平台或短链接不匹配")
    require(str(data.get("buildInstallType", mode)) == mode, "安装策略不一致")
    return data["buildVersion"], int(data["buildVersionNo"])


def current(mode):
    key = os.environ["PGYER_APP_KEY"]
    require(re.fullmatch(r"[A-Za-z0-9_-]+", SHORT) and SHORT.lower() != "xiaotaichat"
            and key and hashlib.sha256(key.encode()).hexdigest() == APP_KEY_SHA256,
            "新 Android 应用 App Key 或短链接未经核实，禁止上传")
    app = success(api("view", appKey=key))
    link = success(api("getByShortcut", buildShortcutUrl=SHORT))
    version = target(app, mode)
    require(target(link, mode) == version and app["buildKey"] == link["buildKey"],
            "App Key 和短链接未指向相同版本")
    return version, app["buildKey"]


def publish(apk, version, mode, notes):
    old, _ = current(mode)
    require(version[1] > old[1], "构建号未递增，已阻止重复上传")
    fields = dict(buildType="android", buildInstallType=mode, buildUpdateDescription=notes)
    if mode == "2":
        fields["buildPassword"] = os.environ["PGYER_INSTALL_PASSWORD"]
    token = success(api("getCOSToken", **fields))
    upload(token, apk)
    deadline = time.monotonic() + 180
    while time.monotonic() < deadline:
        reply = api("buildInfo", buildKey=token["key"])
        if int(reply["code"]) in (1246, 1247):
            time.sleep(5)
            continue
        result = success(reply)
        require(target(result, mode) == version, "发布结果版本不匹配")
        require(current(mode) == (version, result["buildKey"]), "短链接尚未指向本次发布，请人工核对")
        return
    raise Stop("蒲公英处理超时，请先核对版本列表，勿直接重传")


def verify(apk, version, pin):
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools"
    folder = max((p for p in tools.iterdir() if re.fullmatch(r"\d+\.\d+\.\d+", p.name)),
                 key=lambda p: tuple(map(int, p.name.split("."))))
    def run(tool, *args):
        return subprocess.run([folder / tool, *args, apk], capture_output=True,
                              check=True, text=True, env={"PATH": os.environ["PATH"],
                                                          "JAVA_HOME": os.environ["JAVA_HOME"]}).stdout
    cert = run("apksigner", "verify", "--print-certs")
    # Build Tools 37 labels a single v2 signer "V2 Signer:".
    # Reject unknown or extra certificate lines, even alongside a matching one.
    lines = [line for line in cert.splitlines() if "certificate SHA-256 digest:" in line]
    require(len(lines) == 1, "APK 签名证书数量异常，需且仅需一张正式证书")
    match = re.fullmatch(r"(?:Signer #1|V2 Signer:) certificate SHA-256 digest: ([A-Fa-f0-9]{64})",
                         lines[0])
    require(match, "无法识别 apksigner 证书摘要格式")
    require("android debug" not in cert.lower(), "拒绝 Android 调试签名")
    require(re.fullmatch("[a-f0-9]{64}", pin) and match[1].lower() == pin,
            "APK 证书与正式签名指纹不匹配")
    info = run("aapt", "dump", "badging")
    require("application-debuggable" not in info and
            info.startswith(f"package: name='{APP}' versionCode='{version[1]}' versionName='{version[0]}'"),
            "APK 包名、版本或调试标志不符合要求")


def main():
    v = os.environ["VERSION"]
    require(re.fullmatch(r"\d+\.\d+\.\d+\+\d+", v), "版本格式错误")
    name, number = v.split("+")
    version = (name, int(number))
    stem = f"Xiaotai-{v}-android-signed"
    apk = Path("packages") / stem / (stem + ".apk")
    require(apk.is_file() and not apk.is_symlink(), "缺少当次正式 APK，检查 mobile-signing 签名配置，测试包不会上传")
    require((apk.parent / "SOURCE.txt").read_text().strip() == "Commit " + os.environ["GITHUB_SHA"],
            "产物提交不一致")
    digest = hashlib.sha256(apk.read_bytes()).hexdigest()
    require(f"{digest}  ./{apk.name}" in (apk.parent / "SHA256SUMS").read_text().splitlines(),
            "APK 校验和不匹配")
    for key in ("PGYER_API_KEY", "PGYER_APP_KEY", "PGYER_INSTALL_TYPE", "ANDROID_CERT_SHA256"):
        require(os.getenv(key), "pgyer-production 缺少 " + key)
    mode = os.environ["PGYER_INSTALL_TYPE"]
    require(mode in ("1", "2", "3"), "安装方式必须为 1、2 或 3")
    require(bool(os.getenv("PGYER_INSTALL_PASSWORD")) == (mode == "2"),
            "仅密码安装必须配置 PGYER_INSTALL_PASSWORD")
    verify(apk, version, os.environ["ANDROID_CERT_SHA256"].replace(":", "").lower())
    notes = os.getenv("NOTES", "").strip() or f"XiaoTai.Chat Android {v}"
    publish(apk, version, mode, notes)
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as out:
        print(f"[下载 XiaoTai.Chat Android {v}](https://www.pgyer.com/{SHORT})", file=out)


if __name__ == "__main__":
    try:
        main()
    except Stop as exc:
        sys.exit("::error::" + str(exc))
    except Exception:
        sys.exit("::error::校验、网络或响应异常，请核对蒲公英后台，勿直接重传")
