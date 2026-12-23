Detects when a page's layout changes and shows which selectors broke or changed.

## Usage

Compare two saved pages.

	bundle exec layout_drift check BASELINE_FILE NEW_FILE SELECTORS_FILE

The selectors file is YAML. Each selector has one `css` or `xpath` query. `min`, `max`, and `pattern` are optional.

	name: example
	selectors:
	  title:
	    css: h1
	    pattern: 'Ruby.*'
	  sections:
	    xpath: "//h2"
	    min: 1
	    max: 20

`min` and `max` are whole numbers, and the smallest value is 0. `min` cannot be greater than `max`. `pattern` is checked against every match. The detector collapses whitespace and trims the text first. The pattern must match that whole text. Use `.*` when a prefix or suffix should pass.

No matches on the new page is `missing`, unless `min` is 0. With `min` set to 0, a drop to no matches is `count_changed`, and no matches on either page is `ok`. The pattern is not checked when nothing matches.

Five statuses are possible.

- `ok` means the counts and the text match, and any expectations pass.
- `count_changed` means the counts differ. A baseline with no matches and a new page with matches is `count_changed`. It is a change.
- `content_changed` means the counts match and the text differs. It is a change.
- `missing` means the new page has no matches and `min` is not 0. It is broken.
- `unexpected` means the new page has matches and an expectation failed. The line gives the first failure, in the order min, max, pattern. It is broken.

Without `min`, a drop from 30 matches to 1 is only a change. Set `min` when that drop should break the check.

The command prints a verdict, one line per selector, and a structural diff. Each list shows at most 8 entries. When an expectation fails, the detail follows the counts on that line.

Exit 0 when nothing broke. Count and content changes still exit 0. Exit 1 when a selector is `missing` or `unexpected`. Exit 2 when the arguments, the files, or the YAML are wrong. These errors also exit 2.

- An unknown key in a selector.
- A `min` or `max` that is not a whole number of at least 0.
- A `min` greater than `max`.
- A pattern that is not a string, or not a valid regexp.
- A pattern match that times out.

The message is one line on stderr.

The verdict counts broken selectors and changed selectors separately, and it names the broken ones first. Nothing to report stays `layout unchanged`, or `page changed, selectors still match` when the page structure differs. The wording uses `selector` for one and `selectors` for more than one.

Existing checks change in four ways.

- A count change or a content change exits 0. It used to exit 1.
- The verdict counts broken selectors and changed selectors separately.
- `Report#broken` returns selectors that are `missing` or `unexpected`. `Report#changed` returns selectors that are `count_changed` or `content_changed`.
- A baseline count of 0 and a new count above 0 is `count_changed`. It used to be `missing`.

This report is a real run on `spec/fixtures/ruby_wikipedia`. The baseline is the 2022 capture and the new page is the 2024 capture.

```
page changed, 1 selector broke, 5 selectors changed

title                        ok               1 -> 1
toc                          missing          1 -> 0
infobox                      content_changed  1 -> 1
lead                         content_changed  2 -> 2
section_headings             count_changed    4 -> 3
section_headings_xpath       content_changed  3 -> 3
sidebar                      content_changed  1 -> 1

tags added
  button 8
  form 1
  header 2
  i 2
  main 1
  small 1
tags changed
  a 109 -> 92
  b 1 -> 2
  div 31 -> 66
  h2 5 -> 4
  img 4 -> 8
  input 2 -> 4
  label 9 -> 2
  li 56 -> 37
  (7 more)
ids added
  Features
  cite_ref-Ruby_3.3.0_Released_1-0
  cite_ref-about_10-0
  footer-places-disclaimers
  footer-places-wm-codeofconduct
  mw-content-subtitle
  mw-panel-toc
  mw-panel-toc-list
  (29 more)
ids removed
  Table_of_versions
  ca-nstab-main
  ca-talk
  cite_ref-about_11-0
  cite_ref-wikidata-8f6847f04c7d54447443eec11f3486deb8f5b1a8-v3_1-0
  coll-download-as-rl
  contentSub2
  footer-places-disclaimer
  (39 more)
depth +5
```

The same pages with `spec/fixtures/ruby_wikipedia/selectors_with_rules.yml` are another real run. `title` matches `Ruby.*`. `toc` is `missing` because the node is gone. `sidebar` still matches, and its text is empty, so `.+` fails. The block below leaves out the structural diff. That diff is the same as in the report above.

```
page changed, 2 selectors broke, 4 selectors changed

title                        ok               1 -> 1
toc                          missing          1 -> 0
infobox                      content_changed  1 -> 1
lead                         content_changed  2 -> 2
section_headings             count_changed    4 -> 3
section_headings_xpath       content_changed  3 -> 3
sidebar                      unexpected       1 -> 1  pattern ".+" failed for 1 of 1 matches, found ""
```

## Collector

Fetch the pages in `pages/` and store each snapshot in MongoDB.

	bundle exec layout_drift collect PAGES_DIR

`MONGODB_URI` must be a `mongodb` or `mongodb+srv` URI with a database name. The command never prints the URI. A missing URI, a blank URI, or a URI with no database name exits 2.

A snapshot stores the raw HTML, the signature, the page name, and a verdict. The first snapshot for a URL has verdict `baseline`. Each later snapshot stores selector results for the change since the previous HTML, and includes `detail` when an expectation failed. A page file may set `min`, `max`, and `pattern`. Older snapshots that have no `detail` still load, and a verdict already stored is left as it was.

`pages/` has seven pages. They are the Wikipedia main page, the Wikipedia Ruby article, Hacker News, GitHub trending, data.gov, RubyGems, and rubyonrails.org.

The fetcher reads `robots.txt` once per host and skips a path that file disallows. Its user agent is `layout_drift-collector/<version> (+https://github.com/juanjzv/layout_drift)`. It waits at least 3 seconds between requests to one host, or that host's Crawl-delay when the delay is longer. It retries HTTP 429 and 5xx up to 3 times. A numeric Retry-After sets that wait, and the wait is never longer than 60 seconds.

`.github/workflows/collect.yml` runs `layout_drift collect pages` every 6 hours. It reads the repository secret `MONGODB_URI`, and the run fails until that secret is set. A redirect is followed only to an https URL, and each redirect target is checked against its `robots.txt` first.

## Installation

Add this line to your Gemfile.

	gem "layout_drift", github: "juanjzv/layout_drift"

## Development

Install dependencies.

	bundle install

Tests need MongoDB on localhost:27017 or the host in MONGODB_URL. Example:

	docker run --rm -p 27017:27017 mongo:7

Run the specs and the style check.

	bundle exec rspec
	bundle exec rubocop

Specs tagged `mongo` need MongoDB. The others do not.

	bundle exec rspec --tag ~mongo

## Wayback evaluation

`script/wayback_backfill` reads `pages/*.yml` and saves captures under `eval/wayback/`. `script/wayback_compare` writes `eval/results/`. See `docs/evaluation.md`.

Raw HTML under `eval/wayback/` is gitignored. `script/wayback_backfill` fetches it again.

## License

The license is MIT. See [LICENSE](LICENSE).
