"""Posts release notes or a free-form update to the testers' Telegram group.

Usage:
  telegram_notify.py release TAG       # notes of a GitHub Release
  telegram_notify.py message TEXT      # any text (Markdown-ish, see below)
  telegram_notify.py find-chat         # print chat ids the bot has seen
  telegram_notify.py preview TAG       # print the release message, send nothing

Environment:
  TELEGRAM_BOT_TOKEN   bot token from @BotFather (required except preview)
  TELEGRAM_CHAT_ID     group id, e.g. -1001234567890 (release / message)
  TELEGRAM_THREAD_ID   optional topic id when the group uses topics
  TELEGRAM_PIN         "true" pins release messages
  TELEGRAM_FILES       "false" skips sending the release's PDF files
  GITHUB_REPOSITORY, GH_TOKEN / GITHUB_TOKEN   to read the release

Release text = the GitHub Release notes; when they are empty, or only hold the
generic iOS install block, the matching "## <version>" section of CHANGELOG.md
is used instead. Assets of the release (APK, .ipa) are listed as links.

Only the Python standard library is used.
"""
import html
import json
import os
import re
import sys
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIMIT = 4096
IOS_MARKER = "iOS build for sideloading"


def http_json(url, data=None, headers=None):
    body = None
    hdrs = {"User-Agent": "lightweight-baby-release-bot"}
    hdrs.update(headers or {})
    if data is not None:
        body = json.dumps(data).encode()
        hdrs["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=body, headers=hdrs)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        try:
            return json.load(e)
        except Exception:
            raise SystemExit(f"HTTP {e.code} for {url.split('/bot')[0]}")


def tg(method, **params):
    token = os.environ.get("TELEGRAM_BOT_TOKEN", "").strip()
    if not token:
        raise SystemExit("TELEGRAM_BOT_TOKEN secret is not set")
    res = http_json(f"https://api.telegram.org/bot{token}/{method}", params)
    if not res.get("ok"):
        raise TelegramError(res)
    return res["result"]


class TelegramError(Exception):
    def __init__(self, res):
        super().__init__(res.get("description", str(res)))
        self.res = res


def send(text, pin=False):
    chat = os.environ.get("TELEGRAM_CHAT_ID", "").strip()
    if not chat:
        raise SystemExit(
            "TELEGRAM_CHAT_ID is not set. Run the workflow with mode "
            "find-chat-id first, see docs/telegram/SETUP.md")
    params = {"chat_id": chat, "text": text, "parse_mode": "HTML",
              "link_preview_options": {"is_disabled": True}}
    thread = os.environ.get("TELEGRAM_THREAD_ID", "").strip()
    if thread:
        params["message_thread_id"] = int(thread)
    try:
        msg = tg("sendMessage", **params)
    except TelegramError as e:
        new_id = e.res.get("parameters", {}).get("migrate_to_chat_id")
        if not new_id:
            raise SystemExit(f"Telegram: {e}")
        print(f"::warning::The group became a supergroup. Set TELEGRAM_CHAT_ID "
              f"to {new_id}")
        params["chat_id"] = new_id
        msg = tg("sendMessage", **params)
    print(f"Sent message {msg['message_id']} to {msg['chat'].get('title')}")
    if pin:
        try:
            tg("pinChatMessage", chat_id=params["chat_id"],
               message_id=msg["message_id"], disable_notification=True)
        except TelegramError as e:
            print(f"::warning::Could not pin (make the bot an admin): {e}")


def send_document(name, data, caption=""):
    """Uploads a file (≤ 50 MB, the Bot API limit) to the group."""
    token = os.environ["TELEGRAM_BOT_TOKEN"].strip()
    fields = {"chat_id": os.environ["TELEGRAM_CHAT_ID"].strip()}
    thread = os.environ.get("TELEGRAM_THREAD_ID", "").strip()
    if thread:
        fields["message_thread_id"] = thread
    if caption:
        fields["caption"] = caption
    boundary = "----lwb" + os.urandom(8).hex()
    body = b""
    for k, v in fields.items():
        body += (f"--{boundary}\r\nContent-Disposition: form-data; "
                 f'name="{k}"\r\n\r\n{v}\r\n').encode()
    body += (f"--{boundary}\r\nContent-Disposition: form-data; "
             f'name="document"; filename="{name}"\r\n'
             "Content-Type: application/octet-stream\r\n\r\n").encode()
    body += data + f"\r\n--{boundary}--\r\n".encode()
    req = urllib.request.Request(
        f"https://api.telegram.org/bot{token}/sendDocument", data=body,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            res = json.load(r)
    except urllib.error.HTTPError as e:
        res = json.load(e)
    if not res.get("ok"):
        print(f"::warning::Could not send {name}: {res.get('description')}")
    else:
        print(f"Sent {name}")


def send_release_files(rel):
    """PDF guides of the release go to the group as files. APKs are bigger
    than the Bot API's 50 MB limit, so they stay links."""
    for a in rel.get("assets", []):
        if not a["name"].lower().endswith(".pdf") or a["size"] > 50_000_000:
            continue
        req = urllib.request.Request(a["browser_download_url"],
                                     headers={"User-Agent": "lwb-bot"})
        with urllib.request.urlopen(req, timeout=120) as r:
            send_document(a["name"], r.read())


def md_to_html(text):
    """Tiny Markdown subset → Telegram HTML: headings, bullets, **bold**,
    `code`, [text](url). Everything else is escaped."""
    out = []
    for line in text.replace("\r\n", "\n").split("\n"):
        line = line.rstrip()
        m = re.match(r"^#{1,6}\s+(.*)", line)
        if m:
            out.append("<b>" + inline(m.group(1)) + "</b>")
            continue
        m = re.match(r"^(\s*)[-*+]\s+(.*)", line)
        if m:
            out.append(m.group(1) + "• " + inline(m.group(2)))
            continue
        out.append(inline(line))
    return re.sub(r"\n{3,}", "\n\n", "\n".join(out)).strip()


def inline(s):
    parts = []
    pos = 0
    pat = re.compile(r"\[([^\]]+)\]\((https?://[^)\s]+)\)|\*\*(.+?)\*\*|`([^`]+)`")
    for m in pat.finditer(s):
        parts.append(html.escape(s[pos:m.start()], quote=False))
        if m.group(1):
            parts.append(f'<a href="{html.escape(m.group(2))}">'
                         f'{html.escape(m.group(1), quote=False)}</a>')
        elif m.group(3):
            parts.append("<b>" + html.escape(m.group(3), quote=False) + "</b>")
        else:
            parts.append("<code>" + html.escape(m.group(4), quote=False) + "</code>")
        pos = m.end()
    parts.append(html.escape(s[pos:], quote=False))
    return "".join(parts)


def changelog_section(version):
    try:
        with open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8") as f:
            text = f.read()
    except FileNotFoundError:
        return ""
    m = re.search(rf"^##\s+v?{re.escape(version)}\b.*?$(.*?)(?=^##\s|\Z)",
                  text, re.M | re.S)
    return m.group(1).strip() if m else ""


def get_release(tag):
    repo = os.environ.get("GITHUB_REPOSITORY", "VladicaInferno/lightweight-baby")
    headers = {"Accept": "application/vnd.github+json"}
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token:
        headers["Authorization"] = f"Bearer {token}"
    rel = http_json(f"https://api.github.com/repos/{repo}/releases/tags/{tag}",
                    headers=headers)
    if "tag_name" not in rel:
        raise SystemExit(f"Release {tag} not found: {rel.get('message')}")
    return rel


def release_text(rel):
    tag = rel["tag_name"]
    version = tag.lstrip("vV")
    title = rel.get("name") or f"Lightweight Baby {version}"
    body = (rel.get("body") or "").strip()
    notes = body
    if not body or body.startswith(IOS_MARKER):
        notes = changelog_section(version)
    lines = [f"🏋️ <b>{html.escape(title, quote=False)}</b>"]
    if notes:
        lines += ["", md_to_html(notes)]
    links = []
    for a in rel.get("assets", []):
        name = a["name"]
        if name.endswith(".apk"):
            links.append(f'🤖 <a href="{a["browser_download_url"]}">Android: '
                         f'{html.escape(name)}</a>')
        elif name.endswith(".ipa"):
            links.append(f'🍏 <a href="{a["browser_download_url"]}">iPhone: '
                         f'{html.escape(name)}</a>')
    links.append(f'📦 <a href="{rel["html_url"]}">Release page</a>')
    tail = "\n\n" + "\n".join(links)
    head = "\n".join(lines)
    if len(head) + len(tail) > LIMIT:
        # cut at a line break, never inside a tag
        cut = head[: LIMIT - len(tail) - 2]
        cut = cut[: cut.rfind("\n")] if "\n" in cut else ""
        head = cut + "\n…"
    return head + tail


def find_chat():
    updates = tg("getUpdates", allowed_updates=["message", "my_chat_member"])
    seen = {}
    for u in updates:
        for key in ("message", "my_chat_member", "channel_post"):
            chat = (u.get(key) or {}).get("chat")
            if chat:
                seen[chat["id"]] = chat
    if not seen:
        print("The bot has seen no chats yet. Add it to the group, send "
              "/start@<bot_username> there, and run this again.")
        return
    for cid, chat in seen.items():
        name = chat.get("title") or chat.get("username") or chat.get("first_name")
        print(f"{chat['type']:<11} {cid}  {name}")
        if chat["type"] in ("group", "supergroup"):
            print(f"::notice::Group '{name}': TELEGRAM_CHAT_ID = {cid}")


def main(argv):
    if len(argv) < 2:
        raise SystemExit(__doc__)
    mode = argv[1]
    pin = os.environ.get("TELEGRAM_PIN", "").lower() == "true"
    if mode == "find-chat":
        find_chat()
    elif mode in ("release", "preview"):
        rel = get_release(argv[2])
        text = release_text(rel)
        if mode == "preview":
            print(text)
        else:
            send(text, pin=pin)
            if os.environ.get("TELEGRAM_FILES", "true").lower() != "false":
                send_release_files(rel)
    elif mode == "message":
        text = " ".join(argv[2:]).replace("\\n", "\n").strip()
        if not text:
            raise SystemExit("Message text is empty")
        send("📣 " + md_to_html(text)[: LIMIT - 4])
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
