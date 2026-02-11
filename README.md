# article-reader

抓取文章正文内容的 OpenClaw Skill。支持微信公众号及各类网页文章，绕过常见反爬机制。

## 功能

- 提取标题、作者、发布日期、正文（Markdown 格式）
- 下载文章图片
- 支持微信公众号（mp.weixin.qq.com）
- 支持一般博客/新闻网站

## 安装

```bash
# OpenClaw skill 安装
clawhub install article-reader

# 或手动复制到 skills 目录
cp -r article-reader ~/.openclaw/skills/
```

## 使用

```bash
# 抓取文章文字
bash scripts/fetch_article.sh "https://mp.weixin.qq.com/s/xxxxx"

# 含图片下载
bash scripts/fetch_article.sh "URL" --images

# 原始文本（不做 Markdown 转换）
bash scripts/fetch_article.sh "URL" --raw
```

## 依赖

- curl
- python3

## License

MIT
