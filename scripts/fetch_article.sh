#!/bin/bash
# Universal article fetcher with anti-scraping bypass
# Usage: fetch_article.sh <URL> [--images] [--raw]
# --images: download images to /tmp/article_images/
# --raw: output raw text (no markdown formatting)

URL="$1"
shift
DOWNLOAD_IMAGES=false
RAW_MODE=false
for arg in "$@"; do
  case "$arg" in
    --images) DOWNLOAD_IMAGES=true ;;
    --raw) RAW_MODE=true ;;
  esac
done

if [ -z "$URL" ]; then
  echo "Usage: fetch_article.sh <URL> [--images] [--raw]" >&2
  exit 1
fi

TMP=$(mktemp /tmp/article_XXXXXX.html)
trap "rm -f $TMP" EXIT

# Detect site type
IS_WECHAT=false
if echo "$URL" | grep -q "mp.weixin.qq.com"; then
  IS_WECHAT=true
fi

# Fetch with browser-like headers (works for WeChat and most anti-scraping sites)
curl -sL -o "$TMP" -w "%{http_code}" \
  -H "User-Agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" \
  -H "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" \
  -H "Accept-Language: zh-CN,zh;q=0.9,en;q=0.8" \
  -H "Referer: https://www.google.com/" \
  "$URL" > /tmp/article_status.txt 2>/dev/null

HTTP_STATUS=$(cat /tmp/article_status.txt)
if [ "$HTTP_STATUS" != "200" ]; then
  echo "ERROR: HTTP $HTTP_STATUS fetching $URL" >&2
  exit 1
fi

python3 - "$TMP" "$IS_WECHAT" "$DOWNLOAD_IMAGES" "$RAW_MODE" "$URL" << 'PYEOF'
import sys, re, os, urllib.request
from html.parser import HTMLParser

html_file = sys.argv[1]
is_wechat = sys.argv[2] == "true"
download_images = sys.argv[3] == "true"
raw_mode = sys.argv[4] == "true"
url = sys.argv[5]

with open(html_file, "r", encoding="utf-8") as f:
    html = f.read()

# Anti-bot detection
if "环境异常" in html or "请进行验证" in html:
    print("ERROR: Anti-bot verification triggered. Try again later.", file=sys.stderr)
    sys.exit(1)

title = ""
author = ""
pub_date = ""
content_html = ""
images = []
img_dir = "/tmp/article_images"

if is_wechat:
    # WeChat-specific extraction
    m = re.search(r'<h1[^>]*class="rich_media_title"[^>]*>(.*?)</h1>', html, re.DOTALL)
    if m:
        title = re.sub(r'<[^>]+>', '', m.group(1)).strip()

    m = re.search(r'<a[^>]*id="js_name"[^>]*>(.*?)</a>', html, re.DOTALL)
    if m:
        author = re.sub(r'<[^>]+>', '', m.group(1)).strip()

    # Publish date
    m = re.search(r'var ct\s*=\s*"(\d+)"', html)
    if m:
        import datetime
        ts = int(m.group(1))
        pub_date = datetime.datetime.fromtimestamp(ts).strftime("%Y-%m-%d %H:%M")

    m = re.search(r'<div[^>]*id="js_content"[^>]*>(.*?)</div>\s*<script', html, re.DOTALL)
    if not m:
        m = re.search(r'<div[^>]*class="rich_media_content[^"]*"[^>]*>(.*?)</div>\s*(?:<script|<div)', html, re.DOTALL)
    if m:
        content_html = m.group(1)

    images = re.findall(r'data-src="(https?://mmbiz\.qpic\.cn/[^"]+)"', content_html)
    if not images:
        images = re.findall(r'src="(https?://mmbiz\.qpic\.cn/[^"]+)"', content_html)

else:
    # Generic extraction using common patterns
    # Title
    for pattern in [
        r'<h1[^>]*class="[^"]*title[^"]*"[^>]*>(.*?)</h1>',
        r'<h1[^>]*>(.*?)</h1>',
        r'<title>(.*?)</title>',
    ]:
        m = re.search(pattern, html, re.DOTALL | re.IGNORECASE)
        if m:
            title = re.sub(r'<[^>]+>', '', m.group(1)).strip()
            if title:
                break

    # Author
    for pattern in [
        r'<meta[^>]*name="author"[^>]*content="([^"]+)"',
        r'<span[^>]*class="[^"]*author[^"]*"[^>]*>(.*?)</span>',
    ]:
        m = re.search(pattern, html, re.DOTALL | re.IGNORECASE)
        if m:
            author = re.sub(r'<[^>]+>', '', m.group(1)).strip()
            if author:
                break

    # Date
    for pattern in [
        r'<time[^>]*datetime="([^"]+)"',
        r'<meta[^>]*property="article:published_time"[^>]*content="([^"]+)"',
    ]:
        m = re.search(pattern, html, re.IGNORECASE)
        if m:
            pub_date = m.group(1)[:16].replace("T", " ")
            break

    # Content - try article/main tags first
    for pattern in [
        r'<article[^>]*>(.*?)</article>',
        r'<main[^>]*>(.*?)</main>',
        r'<div[^>]*class="[^"]*(?:article|content|post|entry)[^"]*"[^>]*>(.*?)</div>',
    ]:
        m = re.search(pattern, html, re.DOTALL | re.IGNORECASE)
        if m and len(m.group(1)) > 200:
            content_html = m.group(1)
            break

    if not content_html:
        # Fallback: largest text block
        divs = re.findall(r'<div[^>]*>(.*?)</div>', html, re.DOTALL)
        if divs:
            content_html = max(divs, key=lambda x: len(re.sub(r'<[^>]+>', '', x)))

    # Extract images from content
    images = re.findall(r'src="(https?://[^"]+\.(?:jpg|jpeg|png|gif|webp)[^"]*)"', content_html, re.IGNORECASE)

if not content_html:
    print("ERROR: Could not extract article content.", file=sys.stderr)
    sys.exit(1)

# Download images
if download_images and images:
    os.makedirs(img_dir, exist_ok=True)
    for i, img_url in enumerate(images[:30]):  # max 30 images
        ext = "jpg"
        if ".png" in img_url or "wx_fmt=png" in img_url: ext = "png"
        elif ".gif" in img_url or "wx_fmt=gif" in img_url: ext = "gif"
        elif ".webp" in img_url: ext = "webp"
        out_path = os.path.join(img_dir, f"img_{i+1:02d}.{ext}")
        try:
            req = urllib.request.Request(img_url.split("?")[0] if not is_wechat else img_url, headers={
                "User-Agent": "Mozilla/5.0",
                "Referer": url
            })
            with urllib.request.urlopen(req, timeout=10) as resp:
                with open(out_path, "wb") as f_out:
                    f_out.write(resp.read())
        except:
            pass

# Convert HTML to text/markdown
img_idx = [0]
def replace_img(match):
    img_idx[0] += 1
    if download_images and img_idx[0] <= len(images):
        ext = "jpg"
        img_url = images[img_idx[0]-1] if img_idx[0] <= len(images) else ""
        if ".png" in img_url or "wx_fmt=png" in img_url: ext = "png"
        elif ".gif" in img_url or "wx_fmt=gif" in img_url: ext = "gif"
        return f"\n![图片{img_idx[0]}]({img_dir}/img_{img_idx[0]:02d}.{ext})\n"
    return f"\n[图片{img_idx[0]}]\n"

content = content_html
if not raw_mode:
    # Convert some HTML to markdown
    content = re.sub(r'<h[1-3][^>]*>(.*?)</h[1-3]>', lambda m: f"\n## {re.sub(r'<[^>]+>', '', m.group(1)).strip()}\n", content, flags=re.DOTALL)
    content = re.sub(r'<strong[^>]*>(.*?)</strong>', r'**\1**', content, flags=re.DOTALL)
    content = re.sub(r'<b[^>]*>(.*?)</b>', r'**\1**', content, flags=re.DOTALL)
    content = re.sub(r'<em[^>]*>(.*?)</em>', r'*\1*', content, flags=re.DOTALL)
    content = re.sub(r'<li[^>]*>(.*?)</li>', lambda m: f"- {re.sub(r'<[^>]+>', '', m.group(1)).strip()}", content, flags=re.DOTALL)
    content = re.sub(r'<br\s*/?>', '\n', content)
    content = re.sub(r'<p[^>]*>', '\n', content)
    content = re.sub(r'</p>', '\n', content)

content = re.sub(r'<img[^>]+>', replace_img, content)
content = re.sub(r'<[^>]+>', '', content)
content = re.sub(r'&nbsp;', ' ', content)
content = re.sub(r'&amp;', '&', content)
content = re.sub(r'&lt;', '<', content)
content = re.sub(r'&gt;', '>', content)
content = re.sub(r'&quot;', '"', content)
content = re.sub(r'\n\s*\n\s*\n+', '\n\n', content.strip())

# Output
if title:
    print(f"# {title}")
meta = []
if author: meta.append(f"作者：{author}")
if pub_date: meta.append(f"发布：{pub_date}")
if meta:
    print(" | ".join(meta))
if title or meta:
    print()
print(content)

if images:
    print(f"\n---\n共 {len(images)} 张图片", end="")
    if download_images:
        print(f"（已下载到 {img_dir}/）")
    else:
        print("（加 --images 下载图片）")
PYEOF
