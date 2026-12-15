# frozen_string_literal: true

RSpec.describe LayoutDrift::Wayback::Client do
  def clock_state
    { now: 0.0, sleeps: [] }
  end

  def client(state)
    sleeper = lambda do |seconds|
      state[:sleeps] << seconds
      state[:now] += seconds
    end
    described_class.new(sleeper: sleeper, clock: -> { state[:now] })
  end

  def capture_url
    'https://web.archive.org/web/20260902000000id_/https://example.test/a'
  end

  def stub_ok(url, body)
    stub_request(:get, url).to_return(status: 200, body: body)
  end

  def stub_retry(url, status, header: nil)
    headers = header ? { 'Retry-After' => header } : {}
    stub_request(:get, url).to_return(
      { status: status, headers: headers },
      { status: 200, body: '<html>ok</html>' }
    )
  end

  def agents_for(path)
    WebMock::RequestRegistry.instance.requested_signatures.hash.filter_map do |request, _count|
      next unless request.uri.host == 'web.archive.org' && request.uri.path == path

      request.headers['User-Agent']
    end
  end

  def agent_facts
    agent = agents_for('/cdx/search/cdx').first.to_s
    tail = LayoutDrift::Collector::Fetcher::USER_AGENT.split('/', 2).last
    [agent.include?('layout_drift-eval/'), agent.include?('layout_drift-collector/'), agent.end_with?(tail)]
  end

  def record_gets
    seen = []
    allow(LayoutDrift::Collector::Http).to receive(:get) do |uri, _agent|
      seen << uri.request_uri
      [200, '[]', nil, nil, nil]
    end
    seen
  end

  def expected_request_uri
    "/cdx/search/cdx?#{URI.encode_www_form(expected_pairs)}"
  end

  def expected_pairs
    [
      ['url', 'https://example.test/a'],
      ['matchType', 'exact'],
      ['from', '20260901'],
      ['to', '20261210'],
      ['filter', 'statuscode:200'],
      ['filter', '!mimetype:warc/revisit'],
      ['output', 'json'],
      ['fl', 'timestamp,original,statuscode,mimetype']
    ]
  end

  def issue_two(state)
    http = client(state)
    http.cdx('https://example.test/a')
    http.capture(capture_url)
  end

  it 'sends the eval user agent' do
    stub_ok(%r{https://web.archive.org/}, '[]')
    client(clock_state).cdx('https://example.test/a')

    expect(agent_facts).to eq([true, false, true])
  end

  it 'asks CDX for exact 200 captures in the window' do
    seen = record_gets
    client(clock_state).cdx('https://example.test/a')

    expect(seen).to eq([expected_request_uri])
  end

  it 'sleeps the minimum gap between archive requests' do
    state = clock_state
    stub_ok(%r{https://web.archive.org/}, '[]')
    issue_two(state)

    expect(state[:sleeps]).to eq([LayoutDrift::Collector::Fetcher::MIN_GAP])
  end

  it 'retries HTTP 429 and then returns the body' do
    state = clock_state
    stub_retry(capture_url, 429)
    result = client(state).capture(capture_url)

    expect([result.error, result.body, state[:sleeps]]).to eq([nil, '<html>ok</html>', [5]])
  end

  it 'caps a numeric Retry-After at 60' do
    state = clock_state
    stub_retry(capture_url, 429, header: '90')
    client(state).capture(capture_url)

    expect(state[:sleeps]).to eq([60])
  end

  it 'uses backoff when Retry-After is not a number' do
    state = clock_state
    stub_retry(capture_url, 429, header: 'soon')
    client(state).capture(capture_url)

    expect(state[:sleeps]).to eq([5])
  end

  it 'fails a 503 after the backoff sleeps' do
    state = clock_state
    stub_request(:get, capture_url).to_return(status: 503, body: '')
    result = client(state).capture(capture_url)

    expect([result.error, state[:sleeps]]).to eq(['HTTP 503', [5, 15, 45]])
  end
end
