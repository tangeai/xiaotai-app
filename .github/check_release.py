"""Last read-only check before the Pgyer step receives production credentials."""
import http.client
import json
import os
import re
import sys
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import quote

REPO = "tangeai/xiaotai-app"


class Blocked(Exception):
    pass


def get(path):
    # Fixed host and repository. Never follow redirects or URLs from responses.
    conn = http.client.HTTPSConnection("api.github.com", timeout=15)
    try:
        conn.request("GET", f"/repos/{REPO}/{path}", headers={
            "Authorization": "Bearer " + os.environ["GH_TOKEN"],
            "User-Agent": "xiaotai-release-check",
            "Accept": "application/vnd.github+json",
        })
        response = conn.getresponse()
        if response.status != 200:
            raise Blocked(f"无法确认正式 Release 或标签 {path} (HTTP {response.status})")
        return json.load(response)
    finally:
        conn.close()


def tag_commit(tag):
    ref = get("git/ref/tags/" + quote(tag, safe=""))
    if ref["ref"] != "refs/tags/" + tag:
        raise Blocked("GitHub 返回了错误的标签引用")
    obj = ref["object"]
    # Peel annotated tags (including nested ones) with a bounded request count.
    for _ in range(10):
        sha = obj["sha"]
        if not re.fullmatch("[0-9a-f]{40}", sha):
            raise Blocked("无效的 Git 对象 SHA")
        if obj["type"] == "commit":
            return sha
        if obj["type"] != "tag":
            raise Blocked("发布标签未指向提交")
        annotated = get("git/tags/" + sha)
        if annotated["sha"] != sha:
            raise Blocked("附注标签对象 SHA 不一致")
        obj = annotated["object"]
    raise Blocked("附注标签嵌套过深")


def check(repo, ref, version, sha, source):
    if repo != REPO or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+", version):
        raise Blocked("仓库或构建版本无效")
    tag = "v" + version
    if ref != "refs/heads/main":
        if ref not in ("refs/tags/" + tag, "refs/tags/" + tag.split("+")[0]):
            raise Blocked("需要 main 或与构建版本匹配的标签")
        tag = ref.removeprefix("refs/tags/")
    if not re.fullmatch("[0-9a-f]{40}", sha) or source.strip() != "Commit " + sha:
        raise Blocked("签名包 SOURCE.txt 与本次构建提交不一致")

    release = get("releases/tags/" + quote(tag, safe=""))
    if (release.get("tag_name") != tag or release.get("draft") is not False
            or release.get("prerelease") is not False or not release.get("published_at")):
        raise Blocked(f"需要标签 {tag} 的已发布正式 GitHub Release，禁止草稿和预发布")
    try:
        published = datetime.strptime(release["published_at"], "%Y-%m-%dT%H:%M:%SZ")
    except (TypeError, ValueError):
        raise Blocked("Release 发布时间无效") from None
    if published.replace(tzinfo=timezone.utc) > datetime.now(timezone.utc):
        raise Blocked("Release 发布时间未到")
    if tag_commit(tag) != sha:
        raise Blocked(f"Release 标签 {tag} 指向的提交与本次构建及签名包不一致")
    return tag


if __name__ == "__main__":
    try:
        version = os.environ["VERSION"]
        sha = os.environ["GITHUB_SHA"]
        source = Path("packages") / f"Xiaotai-{version}-android-signed" / "SOURCE.txt"
        tag = check(os.environ["GITHUB_REPOSITORY"], os.environ["GITHUB_REF"],
                    version, sha, source.read_text())
        print(f"已核实正式 GitHub Release {tag} 和签名包提交 {sha}")
    except Blocked as exc:
        sys.exit("::error::禁止上传：" + str(exc))
    except Exception:
        sys.exit("::error::禁止上传：请检查签名包来源、GitHub API 连接、只读权限及响应格式")
