# Wayback evaluation

## Method

The window is 1 September 2026 through 10 December 2026. The ISO weeks that meet that window are 2026-W36 through 2026-W50, 15 weeks.

`script/wayback_backfill` reads each file in the collector `pages` directory. It asks the Wayback CDX API for exact captures of that page URL. It keeps status 200 and drops `warc/revisit`. It keeps the earliest timestamp in each ISO week. A week with no kept row stays a gap. The script fetches that capture and saves the HTML under `eval/wayback/`. Those HTML files are gitignored. `script/wayback_backfill` fetches them again.

`script/wayback_compare` reads those manifests. It compares each usable capture with the next usable capture through `LayoutDrift::Detector#compare`. Only usable captures are comparison endpoints. The script writes `eval/results/`.

## Pages

The pages are `data_gov`, `github_trending`, `hacker_news`, `rubygems`, `rubyonrails`, `wikipedia_main_page`, and `wikipedia_ruby`.

That list is every page in the collector `pages` directory. The run uses the same names, URLs, and selectors as the collector. The results describe that config.

## Capture counts

The table uses the count fields in `eval/results/summary.json`.

| Page | Weeks in window | Captures found | Captures fetched | Gaps |
| --- | --- | --- | --- | --- |
| data_gov | 15 | 15 | 15 | 0 |
| github_trending | 15 | 15 | 15 | 0 |
| hacker_news | 15 | 15 | 15 | 0 |
| rubygems | 15 | 14 | 14 | 1 |
| rubyonrails | 15 | 15 | 15 | 0 |
| wikipedia_main_page | 15 | 15 | 15 | 0 |
| wikipedia_ruby | 15 | 15 | 15 | 0 |

The rubygems gap is 2026-W38. No page result lists an excluded capture.

## What the detector caught

The flagged changes are content and counts inside regions that still occupy the same place on the page. Daily lists are noisy because the selector is built to see that list.

Hacker News changed `titles`, `stories`, `scores`, and `sites` on all 14 comparisons. `more` stayed ok on all 14. From 20260901004718 to 20260907005928, `titles` stayed at 30. The first title in the earlier capture is "Google Has Removed MV2 Extensions from the Chrome Web Store, Including UBO". The first title in the later capture is "GrapheneOS Overhauled Default Apps and Secure Clipboard". `sites` went from 29 to 30.

GitHub trending changed `descriptions` and `stars` on all 14 comparisons. `repositories` and `languages` changed on 13. `heading` stayed ok on all 14. From 20260901005639 to 20260907000343, `repositories` went from 16 to 18. The first name in the earlier capture is "THU-MAIC / OpenMAIC". The first name in the later capture is "affaan-m / ECC". `descriptions`, `stars`, and `languages` changed with that list. From 20261123011944 to 20261130021418, `repositories` stayed at 16 and stayed ok. `descriptions` and `stars` were `content_changed` at 16.

The Wikipedia main page changed `featured_article`, `in_the_news`, `on_this_day`, and `did_you_know` on all 14 comparisons. `search` stayed ok on all 14. From 20260901015340 to 20260907000018, `section_headings` went from 8 to 9. The later headings add "From today's featured list". From 20261012000106 to 20261019003513, `section_headings` went from 9 to 10. The later headings add "Help us improve this article!".

The Ruby article changed beyond the infobox on some weeks. From 20261019010202 to 20261027102711, `section_headings` went from 12 to 11. "Critique" is in the earlier heading list and absent from the later list. `lead` went from 63 to 59. `toc` was `content_changed`. `title` and `site_sub` stayed ok. `infobox` was `content_changed` on all 14 Ruby comparisons. From 20260901090603 to 20260908090342, the release line reads "48 days ago" in the earlier capture and "52 days ago" in the later capture. Five comparisons have the v0.1.0 verdict "layout unchanged, 1 selector broke", and the only selector that is not ok is `infobox`. In v0.1.0 a content change counted as broken. Under v0.2 these five are content changes, not breakage.

RubyGems changed header and section copy. From 20260921122915 to 20261001112033, `header_links` went from 25 to 23. The earlier header includes a second "RubyGems" link and a "Sign out" link. The later header omits those two links. `sections` stayed at 2. The earlier first heading is "RubyGems". The later first heading is "About". From 20261123043116 to 20261130112022, `sections` went from 2 to 5. The later headings add "Ruby Alliance", "RubyGems Supporters", and "Infrastructure Donors". `footer` was `content_changed`. `header_links` stayed at 27 and stayed ok.

`rubyonrails` has 14 comparisons. `changed_count` is 0 and `broken_comparison_count` is 0. `heading`, `sections`, `nav`, `footer_links`, and `code_samples` stayed ok on every pair.

## False positives and misses

One reader opened the two HTML files for each flagged selector. A selector counted as a real change when its visible text differed. A false flag would be a status other than ok on a region whose markup and text did not change. No comparison in this run is that case.

The Hacker News list, the GitHub trending list, and the Wikipedia main page blocks are real changes, and they are noisy because those regions are replaced on a short cycle. The Ruby infobox often moves only the relative date. The RubyGems header and section edits are real link and heading text.

Three `data_gov` comparisons have the verdict "page changed, selectors still match". `hero`, `search`, `banner`, `nav`, and `datasets_chart` stayed ok. From 20261026021812 to 20261102000520, the signature lists added ids `aa` and `cLayer_1-2` and removed ids `aaa` and `acLayer_1-2`. The `hero`, `search`, `banner`, and `nav` markup is unchanged. From 20261116033606 to 20261123001107, the signature changes `div` from 91 to 90, `p` from 9 to 10, and `ul` from 6 to 5.

Three `rubygems` comparisons have that same verdict, and all five selectors have the same markup and the same text. The diffs include a `button` count change from 8 to 9, the reverse on the next pair, and a later change from 5 to 6. Those nodes sit outside the five selectors.

`datasets_chart` is a miss on every `data_gov` comparison. The status stays ok. On 20261026021812 to 20261102000520 the node text is empty in both files, and the title attribute stays "Datasets grouped by when metadata was last modified". The `data-metric` values on `#datagov-bar-chart-datasets` change from `[10332, 333154, 45913, 41871]` to `[10258, 344299, 21233, 159482]`. The detector compares visible text, so the attribute change stays ok.

The RubyGems search field is a miss on 20260921122915 to 20261001112033. The status stays ok. The later file uses an orange focus border and extra outline classes. The earlier file uses a neutral focus border. The visible text does not change. On that same pair the `footer` markup grows from 4253 bytes to 4883 bytes and the status stays ok. On 20261130112022 to 20261208194404 the `footer` markup shrinks by 2 bytes and the status stays ok.

Wikipedia main page `section_headings` stays ok on 20261019003513 to 20261026012645. The count stays 10 and the heading text stays the same. The later markup is shorter. The first difference is the span id `mwFw` in the earlier file and `mwFA` in the later file.

rubyonrails.org is a miss on 20260914045156 to 20260921231926. The banner link text changes. The earlier text says the Rails World 2026 agenda is live. The later text announces the opening keynote. That anchor sits outside `nav`, `footer`, and `.common-code`. The five selectors stay ok, and the signature is unchanged.

Wikipedia Ruby `lead` stays ok on 20260928003214 to 20261005053008. The count stays 63. One paragraph grows from 855 bytes to 875 bytes because the concurrency link gains `class="mw-redirect"`. The visible text stays the same.

## Limitations

Wayback captures in this run are not a fixed-interval sample. The backfill keeps one capture per week, the earliest timestamp in that week. Rubygems has no capture for 2026-W38.

No capture was an archive error or an access wall. Every saved file contains a script tag. These results say nothing about pages outside this sample.

One reader judged the flagged HTML. Excerpts from Wikipedia in this document and in `eval/results/` are by Wikipedia contributors and are available under the [CC BY-SA 4.0 license](https://creativecommons.org/licenses/by-sa/4.0/). The captures are re-fetched from the Internet Archive. They are not stored in this repo. The sample is these seven pages.

## v0.2 rerun

v0.2 changes what counts as broken. A selector is broken only when the new page has no matches (`missing`), or when it fails a `min`, `max`, or `pattern` expectation (`unexpected`). Count and content changes are reported as changes. This section reruns the same comparisons under v0.2, without rules and with rules.

### How the rerun was done

The captures are the ones listed in `eval/wayback/*/captures.json`. Each was fetched again from its committed `wayback_url`, one request at a time with a pause between requests. `script/wayback_backfill` was not run, and the CDX API was not queried again. All 104 captures matched the committed `sha256` and `byte_size`, so no capture and no comparison was left out. The v0.1.0 code, run again on these captures, wrote the same `summary.csv` and the same page files as the committed `eval/results/`.

Three runs used the same 97 comparisons:

- v0.1.0, with the selectors in `pages/`.
- v0.2 without rules, with the same selectors in `pages/`.
- v0.2 with rules, with the selectors in `eval/rules/`.

The committed v0.1.0 results stay in `eval/results/`. The v0.2 results are in `eval/results/v0.2-without-rules/` and `eval/results/v0.2-with-rules/`.

### How the rules were written

The rules in `eval/rules/` were written from the first capture of each page only. That capture and the page's YAML file were the only page data available to the session that wrote them. The rules were committed before the later captures were fetched for this rerun, and they were not adjusted afterwards.

This does not make the rules independent of the later captures. The original evaluation had already compared those later captures with v0.1.0, and its results were in the repo. The claim is only that the session that wrote the rules did not see them.

Every rule file loads, and every selector is `ok` when its first capture is compared with itself.

### Three-way counts

A comparison is "broken" when at least one selector is broken, "changed only" when no selector is broken and at least one changed, and "ok" otherwise. In v0.1.0 a count or content change counted as broken, so v0.1.0 has no "changed only" comparisons.

| Page | Comparisons | v0.1.0 broken | v0.2 without rules: broken / changed only / ok | v0.2 with rules: broken / changed only / ok |
| --- | --- | --- | --- | --- |
| data_gov | 14 | 0 | 0 / 0 / 14 | 0 / 0 / 14 |
| github_trending | 14 | 14 | 0 / 14 / 0 | 2 / 12 / 0 |
| hacker_news | 14 | 14 | 0 / 14 / 0 | 2 / 12 / 0 |
| rubygems | 13 | 4 | 0 / 4 / 9 | 0 / 4 / 9 |
| rubyonrails | 14 | 0 | 0 / 0 / 14 | 0 / 0 / 14 |
| wikipedia_main_page | 14 | 14 | 0 / 14 / 0 | 0 / 14 / 0 |
| wikipedia_ruby | 14 | 14 | 0 / 14 / 0 | 0 / 14 / 0 |
| Total | 97 | 60 | 0 / 60 / 37 | 4 / 56 / 37 |

No selector had 0 matches in any of these captures, on either side of a comparison. So v0.2 without rules flags 0 of 97 comparisons as broken. That shows fewer false alarms. It does not show that real breakage is caught. No selector reached 0 matches in these captures, and only some of the comparisons were opened and checked by hand.

### Failed rules

The run with rules flagged 4 comparisons, each on one selector. Both captures of each were opened.

| Page | Baseline | New | Selector | Rule | Found | Verdict |
| --- | --- | --- | --- | --- | --- | --- |
| github_trending | 20260921020009 | 20260928014247 | stars | pattern `\d{1,3}(?:,\d{3})+`, min 1 | 1 of 9 matches is "825" | false alarm, rule too tight |
| github_trending | 20261102025523 | 20261109000511 | stars | pattern `\d{1,3}(?:,\d{3})+`, min 1 | 1 of 9 matches is "835" | false alarm, rule too tight |
| hacker_news | 20260901004718 | 20260907005928 | sites | pattern `[a-z0-9-]+(?:\.[a-z0-9-]+)+(?:/[a-z0-9-]+)?`, min 1 | 1 of 30 matches is "twitter.com/liquid_btc" | false alarm, rule too tight |
| hacker_news | 20261130001017 | 20261207005708 | sites | pattern `[a-z0-9-]+(?:\.[a-z0-9-]+)+(?:/[a-z0-9-]+)?`, min 1 | 1 of 30 matches is "twitter.com/rohanpaul_ai" | false alarm, rule too tight |

GitHub trending `stars`: the pattern requires a comma, because every star count in the first capture was 1,000 or more. In the new capture of 20260928014247, the "825" belongs to willfaust / Madeira, and in 20261109000511 the "835" belongs to dsx-ai-factory / nvke. Both are real stargazer links in normal repository rows, and the page has 9 repository rows in each case. The selector did not break. GitHub writes counts under 1,000 without a comma.

Hacker News `sites`: the pattern allows letters, digits and hyphens, because the first capture had no site label with an underscore. Both found labels are real `.sitestr` values next to their stories, "twitter.com/liquid_btc" and "twitter.com/rohanpaul_ai". In the second pair, "twitter.com/game00dev" also appears. The selector did not break. A Twitter or X profile link can contain an underscore.

All 4 failed rules are false alarms caused by patterns that were too tight. None is a broken selector.

### The GitHub trending 16 to 8 pair

From 20261005005641 to 20261012000138, `repositories`, `stars`, and `languages` went from 16 to 8, and `descriptions` went from 15 to 8. The run with rules reports all four as `count_changed`, and the verdict is "page changed, 4 selectors changed". The later capture is a complete page: it ends with `</html>` and contains 8 `article.Box-row` rows, while the earlier one contains 16. Each later row has a repository name, a description, a star count, and a language. The list is shorter, and the selectors still read it. No rule failed on this pair. Without a `min` above 1 on these lists, a drop like this is only a change.

### Sample of comparisons without a failed rule

To look for missed breakage, 93 comparisons had no broken selector in the run with rules. They were listed by page in the order above, then by time. Twelve were picked at even spacing: positions 0, 7, 15, 23, 31, 38, 46, 54, 62, 69, 77, and 85 of that list. For each, both captures were opened, and each selector's matches, tag names, and text were compared.

| Page | Baseline | New | Result with rules | What the captures show |
| --- | --- | --- | --- | --- |
| data_gov | 20260901011850 | 20260907014709 | ok | Same matches, tags, and text for all 5 selectors. |
| data_gov | 20261019013753 | 20261026021812 | ok | Same matches, tags, and text for all 5 selectors. |
| github_trending | 20260907000343 | 20260914001816 | changed only | The list went from 18 to 19 rows. Names, descriptions, stars, and languages are still repository data. |
| github_trending | 20261116000900 | 20261123011944 | changed only | The list went from 12 to 16 rows. The matches are still repository data. |
| hacker_news | 20261012000630 | 20261019003946 | changed only | 30 stories on both sides, with new titles. `scores` and `sites` went from 29 to 30. `more` is still "More". |
| rubygems | 20260901051416 | 20260907233119 | ok | Same selector matches and text. The page structure changed outside the selectors. |
| rubygems | 20261104041710 | 20261109014230 | ok | Same selector matches and text. |
| rubyonrails | 20260921231926 | 20260929041146 | ok | Same selector matches and text. |
| rubyonrails | 20261116120058 | 20261123021400 | ok | Same selector matches and text. |
| wikipedia_main_page | 20260928003806 | 20261005000521 | changed only | The featured article, in the news, on this day, and did you know blocks show new daily content in the same regions. |
| wikipedia_main_page | 20261123005040 | 20261130001034 | changed only | The same four blocks show new daily content in the same regions. |
| wikipedia_ruby | 20261012001418 | 20261019010202 | changed only | Only `infobox` changed, and it is still the infobox table. |

In these 12 comparisons, no selector had stopped matching or started returning a different kind of content. This is a sample, not a check of all 93.

### What the rerun shows

- v0.1.0 flagged 60 of 97 comparisons. v0.2 without rules flags 0, and reports those 60 as changed only.
- v0.2 with rules flags 4 of 97, and all 4 are false alarms from patterns that were too tight.
- No selector reached 0 matches, and no breakage was found in the comparisons that were opened: the 4 flagged with rules, the GitHub trending 16 to 8 pair, and the 12 sampled comparisons. So this rerun cannot show whether the rules catch a selector that breaks.
- The GitHub trending 16 to 8 pair is only a change under the rules, because the lists only require `min: 1`.
