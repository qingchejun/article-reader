---
name: article-reader
description: 抓取文章正文内容。支持微信公众号及各类网页文章，绕过常见反爬机制，提取标题、作者、发布日期、正文（Markdown格式）和图片。当用户发送文章链接让你阅读/学习/分析时使用此技能。
---

# Article Reader — 文章内容抓取

## 使用场景

- 用户发送文章链接（微信公众号、博客、新闻等）要求阅读或学习
- 需要提取文章正文用于分析、总结、参考
- `web_fetch` 无法获取正文时（如微信公众号反爬）

## 使用方法

### 基础用法（提取文字）

```bash
bash scripts/fetch_article.sh "https://mp.weixin.qq.com/s/xxxxx"
```

### 含图片下载

```bash
bash scripts/fetch_article.sh "URL" --images
```

图片下载到 `/tmp/article_images/`，可用 `image` 工具识别图片内容。

### 原始文本（不做 Markdown 转换）

```bash
bash scripts/fetch_article.sh "URL" --raw
```

## 工作流程

1. 收到文章链接 → 先判断是否微信公众号链接
2. 微信链接 → 直接用本 skill 抓取
3. 非微信链接 → 先试 `web_fetch`，如果正文为空或过短，再用本 skill
4. 需要图片内容 → 加 `--images` 下载后用 `image` 工具逐张识别

## 输出格式

```
# 文章标题
作者：xxx | 发布：2026-01-01 12:00

正文内容（Markdown 格式）...

---
共 X 张图片（加 --images 下载图片）
```

## 支持的网站

- ✅ 微信公众号（mp.weixin.qq.com）
- ✅ 一般博客/新闻网站
- ✅ 有基础反爬的网站（通过浏览器 UA 绕过）
- ❌ 需要登录的付费内容
- ❌ 触发验证码时会报错，稍后重试

## 注意事项

- 仅用于学习和研究，勿大规模爬取
- 微信文章图片有防盗链，下载时自动带 Referer
- 最多下载 30 张图片
