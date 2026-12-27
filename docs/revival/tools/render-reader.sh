#!/bin/bash
# Renders Grove's real Reader page (ReaderTemplate.page) without Xcode.
# It compiles the template lines out of ReaderModeWebView.swift with a plain
# Swift toolchain, so the output is the app's own HTML, not a copy of it.
# Usage: render-reader.sh <ReaderModeWebView.swift> <out.html> [light|dark] [step] [wide]
set -e
here="$(cd "$(dirname "$0")" && pwd)"; root="$here/../../.."
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
{
  echo 'import Foundation'
  sed -n '/^struct ReadableArticle/,/^}/p' "$root/grove/Sources/Services/ArticleReaderService.swift"
  sed -n '/^struct ReaderTypographySettings/,/^\/\/ MARK: - Reader Mode Web View/p' "$1" \
    | sed "s|Bundle.main.url(forResource: face.file, withExtension: \"ttf\", subdirectory: \"Fonts\")|Optional(URL(fileURLWithPath: ProcessInfo.processInfo.environment[\"GROVE_FONTS\"]! + \"/\" + face.file + \".ttf\"))|"
} > "$work/Template.swift"
cat > "$work/main.swift" <<'S'
import Foundation
let a = CommandLine.arguments
let body = try! String(contentsOfFile: a[1], encoding: .utf8)
let words = body.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression).split(whereSeparator: \.isWhitespace).count
let article = ReadableArticle(title: "Keep the Loop Small", byline: "Sample Author", contentHTML: body, textContent: "", length: 0, excerpt: nil, sourceURLString: "https://example.com/loop", extractedAt: .now, wordCount: words)
var t = ReaderTypographySettings(); t.sizeStep = Int(a[4])!; t.isWide = a[5] == "wide"
var html = ReaderTemplate.page(article: article, typography: t, isDark: a[3] == "dark", readMinutes: article.readMinutes)
html = html.replacingOccurrences(of: "</body>", with: "<script>\(ReaderTemplate.syntaxHighlightJS)</script></body>")
try! html.write(toFile: a[2], atomically: true, encoding: .utf8)
S
hl=$(grep -oE "static let [a-zA-Z]*[hH]ighlight[a-zA-Z]*Code[a-zA-Z]*|static let [a-zA-Z]*[cC]ode[a-zA-Z]*JS" "$1" | head -1 | awk '{print $3}')
[ -n "$hl" ] && sed -i "s/ReaderTemplate.syntaxHighlightJS/ReaderTemplate.$hl/" "$work/main.swift"
${SWIFTC:-swiftc} -swift-version 5 -o "$work/render" "$work/Template.swift" "$work/main.swift"
GROVE_FONTS="$root/grove/Resources/Fonts" "$work/render" "$here/sample-article.html" "$2" "${3:-light}" "${4:-1}" "${5:-narrow}"
