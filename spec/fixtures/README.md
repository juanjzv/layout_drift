# Ruby Wikipedia fixtures

These files are trimmed captures of the English Wikipedia article [Ruby (programming language)](https://en.wikipedia.org/wiki/Ruby_(programming_language)).

Wikipedia text is CC BY-SA 4.0. Attribute the article's contributors. The page history is at <https://en.wikipedia.org/w/index.php?title=Ruby_(programming_language)&action=history>.

## Captures

`before.html` is the 2022-06-01 20:24:19 UTC capture. The skin is Vector legacy.

<https://web.archive.org/web/20220601202419id_/https://en.wikipedia.org/wiki/Ruby_(programming_language)>

`after.html` is the 2024-06-03 00:12:57 UTC capture. The skin is Vector 2022.

<https://web.archive.org/web/20240603001257id_/https://en.wikipedia.org/wiki/Ruby_(programming_language)>

The captures use `id_` URLs, so the HTML has no Wayback toolbar.

## How they were trimmed

`script/trim_wikipedia_fixtures.rb` deletes whole nodes and copies every other byte unchanged. Both files use the same rules.

- HTML comments.
- `script`, `style`, and `link` elements.
- `meta` elements whose start tag does not contain `charset`.
- `#catlinks`.
- `#p-lang`, `#p-lang-btn`, and `#right-navigation`.
- Elements whose class tokens include `vector-page-toolbar` or `vector-user-links`.
- Inside `.mw-parser-output`, every direct child after the lead except the first three `h2` elements. The lead is every direct child before the first `h2`, which keeps the infobox, the in-article table of contents, and the opening paragraphs.
- Inside `table.infobox`, every `tr` after the first 12.
- Nested `ul` and `ol` lists under `#toc` and `#vector-toc`. The table of contents and its top-level entries stay.

The footer and the remaining navigation stay. No tag, attribute, or text inside a retained node was edited or added.
