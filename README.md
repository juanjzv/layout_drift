Detects when a page's layout changes and shows which CSS or XPath selectors broke.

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

## License

The license is MIT. See [LICENSE](LICENSE).
