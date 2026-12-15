# frozen_string_literal: true

require 'stringio'
require 'tmpdir'

RSpec.describe LayoutDrift::Wayback::Backfill do
  def clock_state
    { now: 0.0, sleeps: [] }
  end

  def sleeper_for(state)
    lambda do |seconds|
      state[:sleeps] << seconds
      state[:now] += seconds
    end
  end

  def capture_url
    'https://web.archive.org/web/20260902120000id_/https://example.test/a'
  end

  def page_yaml
    <<~YAML
      name: sample
      url: https://example.test/a
      selectors:
        title:
          css: h1
    YAML
  end

  def cdx_body
    [
      %w[timestamp original statuscode mimetype],
      ['20260902120000', 'https://other.test/a', '200', 'text/html']
    ].to_json
  end

  def html_body
    "<html><h1>Title</h1>#{'a' * 600}</html>"
  end

  def build_state
    state = clock_state.merge(pages: Dir.mktmpdir, dest: Dir.mktmpdir)
    File.write(File.join(state[:pages], 'sample.yml'), page_yaml)
    stub_request(:get, %r{https://web.archive.org/cdx/search/cdx}).to_return(status: 200, body: cdx_body)
    stub_request(:get, capture_url).to_return(status: 200, body: html_body)
    state
  end

  def run_backfill(state, output)
    described_class.run(
      state[:pages], state[:dest],
      sleeper: sleeper_for(state), clock: -> { state[:now] }, output: output
    )
  end

  def hits(url)
    WebMock::RequestRegistry.instance.times_executed(WebMock::RequestPattern.new(:get, url))
  end

  def stub_cdx(body, status: 200)
    stub_request(:get, %r{https://web.archive.org/cdx/search/cdx}).to_return(status: status, body: body)
  end

  def file_sha(state)
    Digest::SHA256.file(File.join(state[:dest], 'sample', '20260902120000.html')).hexdigest
  end

  def manifest_sha(state)
    manifest = JSON.parse(File.read(File.join(state[:dest], 'sample', 'captures.json')))
    manifest['captures'].first['sha256']
  end

  def expected_output
    "sample: found 1, fetched 1, gaps 14, excluded 0\ndone: found 1, fetched 1, gaps 14, excluded 0\n"
  end

  it 'skips a second fetch when the file and sha256 match' do
    state = build_state
    2.times { run_backfill(state, StringIO.new) }

    expect([hits(%r{/cdx/search/cdx}), hits(capture_url), file_sha(state)]).to eq([2, 1, manifest_sha(state)])
  end

  it 'prints found, fetched, gaps, and excluded' do
    output = StringIO.new
    run_backfill(build_state, output)

    expect(output.string).to eq(expected_output)
  end

  it 'keeps a stored manifest when a later CDX request fails' do
    state = build_state
    run_backfill(state, StringIO.new)
    stub_cdx('', status: 503)
    run_backfill(state, StringIO.new)

    expect([hits(capture_url), manifest_sha(state)]).to eq([1, file_sha(state)])
  end

  it 'keeps a stored manifest when a later CDX body has no rows' do
    state = build_state
    run_backfill(state, StringIO.new)
    stub_cdx([%w[timestamp original statuscode mimetype]].to_json)
    run_backfill(state, StringIO.new)

    expect([hits(capture_url), manifest_sha(state)]).to eq([1, file_sha(state)])
  end
end
