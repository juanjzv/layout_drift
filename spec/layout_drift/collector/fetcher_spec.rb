# frozen_string_literal: true

RSpec.describe LayoutDrift::Collector::Fetcher do
  def clock_state
    { now: 0.0, sleeps: [] }
  end

  def build_fetcher(state)
    sleeper = lambda do |seconds|
      state[:sleeps] << seconds
      state[:now] += seconds
    end
    described_class.new(sleeper: sleeper, clock: -> { state[:now] })
  end

  def prepare(host, robots: "User-agent: *\nAllow: /\n", robots_status: 200)
    stub_request(:get, %r{\Ahttps://#{Regexp.escape(host)}/}).to_return(
      status: 200, body: '<html>ok</html>', headers: { 'Content-Type' => 'text/html' }
    )
    stub_request(:get, "https://#{host}/robots.txt").to_return(status: robots_status, body: robots)
    clock_state
  end

  def fetch_twice(state, first, second)
    fetcher = build_fetcher(state)
    fetcher.fetch(first)
    fetcher.fetch(second)
  end

  def stub_retry(url, status:, header: nil)
    headers = header ? { 'Retry-After' => header } : {}
    stub_request(:get, url).to_return(
      { status: status, headers: headers },
      { status: 200, body: '<html>ok</html>', headers: { 'Content-Type' => 'text/html' } }
    )
  end

  def stub_redirect(from, target)
    stub_request(:get, from).to_return(status: 302, headers: { 'Location' => target })
  end

  def redirect_to(host, path, robots: "User-agent: *\nAllow: /\n")
    state = prepare('a.test')
    prepare(host, robots: robots)
    stub_redirect('https://a.test/start', "https://#{host}#{path}")
    build_fetcher(state).fetch('https://a.test/start')
  end

  def stub_body(url, body)
    stub_request(:get, url).to_return(status: 200, body: body, headers: { 'Content-Type' => 'text/html' })
  end

  def hits(url)
    pattern = WebMock::RequestPattern.new(:get, url)
    WebMock::RequestRegistry.instance.times_executed(pattern)
  end

  def page_agents(url)
    target = URI(url)
    WebMock::RequestRegistry.instance.requested_signatures.hash.filter_map do |request, _count|
      next unless request.uri.host == target.host && request.uri.path == target.path

      request.headers['User-Agent']
    end
  end

  it 'skips a path robots.txt disallows without requesting it' do
    state = prepare('example.test', robots: "User-agent: *\nDisallow: /\n")
    outcome = build_fetcher(state).fetch('https://example.test/secret')

    expect([outcome.kind, outcome.reason, hits('https://example.test/secret')]).to eq([:skipped, 'robots.txt', 0])
  end

  it 'fetches an allowed page with the collector user agent' do
    state = prepare('example.test')
    outcome = build_fetcher(state).fetch('https://example.test/wiki')

    expect([outcome.kind, outcome.html, page_agents('https://example.test/wiki')]).to eq(
      [:html, '<html>ok</html>', [described_class::USER_AGENT]]
    )
  end

  it 'fetches a page when robots.txt is missing' do
    state = prepare('example.test', robots_status: 404, robots: '')
    outcome = build_fetcher(state).fetch('https://example.test/a')

    expect([outcome.kind, outcome.html]).to eq([:html, '<html>ok</html>'])
  end

  it 'skips the page when robots.txt stays on a server error' do
    state = prepare('example.test', robots_status: 500, robots: '')
    outcome = build_fetcher(state).fetch('https://example.test/a')
    observed = [outcome.kind, outcome.reason, hits('https://example.test/a'), hits('https://example.test/robots.txt')]

    expect(observed).to eq([:skipped, 'robots.txt', 0, 4])
  end

  it 'waits at least 3 seconds between requests to one host' do
    state = prepare('example.test')
    fetch_twice(state, 'https://example.test/a', 'https://example.test/b')

    expect(state[:sleeps]).to eq([3, 3])
  end

  it 'waits the crawl delay between robots.txt and each page' do
    state = prepare('example.test', robots: "User-agent: *\nCrawl-delay: 30\nAllow: /\n")
    fetch_twice(state, 'https://example.test/a', 'https://example.test/b')

    expect(state[:sleeps]).to eq([30, 30])
  end

  it 'sleeps Retry-After seconds once and then returns the page' do
    state = prepare('example.test')
    stub_retry('https://example.test/a', status: 429, header: '7')
    outcome = build_fetcher(state).fetch('https://example.test/a')

    expect([outcome.kind, outcome.html, state[:sleeps]]).to eq([:html, '<html>ok</html>', [3, 7]])
  end

  it 'fails an HTTP 503 after the backoff sleeps' do
    state = prepare('example.test')
    stub_request(:get, 'https://example.test/a').to_return(status: 503, body: '')
    outcome = build_fetcher(state).fetch('https://example.test/a')

    expect([outcome.kind, outcome.reason, state[:sleeps]]).to eq([:failed, 'HTTP 503', [3, 5, 15, 45]])
  end

  it 'does not request a redirect target robots.txt disallows' do
    outcome = redirect_to('b.test', '/nope', robots: "User-agent: *\nDisallow: /nope\n")
    observed = [outcome.kind, outcome.reason, hits('https://b.test/nope'), hits('https://b.test/robots.txt')]

    expect(observed).to eq([:skipped, 'robots.txt', 0, 1])
  end

  it 'does not follow a redirect to plain http' do
    state = prepare('a.test')
    stub_redirect('https://a.test/start', 'http://b.test/land')
    outcome = build_fetcher(state).fetch('https://a.test/start')

    expect([outcome.kind, outcome.reason]).to eq([:failed, 'HTTP 302'])
  end

  it 'follows an allowed redirect and returns the final HTML' do
    outcome = redirect_to('b.test', '/land')

    expect([outcome.kind, outcome.html, hits('https://b.test/land')]).to eq([:html, '<html>ok</html>', 1])
  end

  it 'fails a body larger than the cap' do
    state = prepare('example.test')
    stub_body('https://example.test/big', 'x' * (described_class::BODY_CAP + 1))
    outcome = build_fetcher(state).fetch('https://example.test/big')

    expect([outcome.kind, outcome.reason, outcome.html]).to eq([:failed, 'body too large', nil])
  end

  def fetch_body(body, content_type)
    stub_request(:get, 'https://enc.test/robots.txt').to_return(status: 404)
    stub_request(:get, 'https://enc.test/page').to_return(
      status: 200, body: body, headers: { 'Content-Type' => content_type }
    )
    described_class.new(sleeper: ->(_) {}, clock: -> { 0.0 }).fetch('https://enc.test/page')
  end

  it 'returns UTF-8 HTML when the response body is raw bytes with curly quotes' do
    outcome = fetch_body("<html><p>it\xE2\x80\x99s</p></html>".b, 'text/html; charset=utf-8')

    expect([outcome.kind, outcome.html.encoding, outcome.html.valid_encoding?])
      .to eq([:html, Encoding::UTF_8, true])
  end

  it 'transcodes a declared ISO-8859-1 body to UTF-8' do
    outcome = fetch_body("<html><p>caf\xE9</p></html>".b, 'text/html; charset=ISO-8859-1')

    expect(outcome.html).to eq('<html><p>café</p></html>')
  end

  it 'replaces invalid bytes when no charset is declared' do
    outcome = fetch_body("<html><p>\xFF</p></html>".b, 'text/html')

    expect(outcome.html).to eq("<html><p>\uFFFD</p></html>")
  end
end
