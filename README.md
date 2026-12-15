Detects when a page's layout changes and shows which CSS or XPath selectors broke.

## Usage

Compare two saved pages.

	bundle exec layout_drift check BASELINE_FILE NEW_FILE SELECTORS_FILE

The selectors file is YAML. Each selector has one `css` or `xpath` query.

	name: example
	selectors:
	  title:
	    css: h1
	  sections:
	    xpath: "//h2"

The command prints a verdict, one line per selector, and a structural diff. Each list shows at most 8 entries.

Exit 0 when every selector is ok. Exit 1 when at least one selector broke. Exit 2 when the arguments or the files are wrong. A usage error prints one line to stderr.

This report is a real run on `spec/fixtures/ruby_wikipedia`. The baseline is the 2022 capture and the new page is the 2024 capture.

```
page changed, 6 selectors broke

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

## Collector

Fetch the pages in `pages/` and store each snapshot in MongoDB.

	bundle exec layout_drift collect PAGES_DIR

`MONGODB_URI` must be a `mongodb` or `mongodb+srv` URI with a database name. The command never prints the URI. A missing URI, a blank URI, or a URI with no database name exits 2.

A snapshot stores the raw HTML, the signature, the page name, and a verdict. The first snapshot for a URL has verdict `baseline`. Each later snapshot stores selector results for the change since the previous HTML.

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
