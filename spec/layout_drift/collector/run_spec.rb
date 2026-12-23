# frozen_string_literal: true

require 'stringio'
require 'tmpdir'

RSpec.describe LayoutDrift::Collector::Run, :mongo do
  let(:dir) { Dir.mktmpdir }
  let(:url) { 'https://example.test/ruby' }
  let(:html) { '<html><h1 id="t">Ruby</h1></html>' }

  def write_page
    File.write(File.join(dir, 'ruby.yml'), <<~YAML)
      name: ruby
      url: #{url}
      selectors:
        title:
          css: "#t"
    YAML
  end

  def stub_html(body)
    stub_request(:get, 'https://example.test/robots.txt').to_return(status: 404)
    stub_request(:get, url).to_return(
      status: 200, body: body, headers: { 'Content-Type' => 'text/html' }
    )
  end

  def prepare(body)
    write_page
    stub_html(body)
  end

  def collect
    described_class.call(dir, sleeper: ->(_) {}, output: StringIO.new)
  end

  def collect_id
    prepare(html)
    collect
    LayoutDrift::Snapshot.find_by(url: url).id
  end

  def latest
    LayoutDrift::Snapshot.where(url: url).order_by(captured_at: :desc).first
  end

  def baseline_row(snapshot)
    [snapshot.html, snapshot.signature, snapshot.page, snapshot.verdict, snapshot.selector_results]
  end

  it 'stores a baseline on the first run' do
    prepare(html)
    collect
    found = LayoutDrift::Snapshot.find_by(url: url)

    expect(baseline_row(found)).to eq([html, LayoutDrift::Signature.compute(html), 'ruby', 'baseline', nil])
  end

  it 'stores a page whose response body is raw bytes with a curly quote' do
    body = "<html><h1 id=\"t\">it\xE2\x80\x99s Ruby</h1></html>".b
    prepare(body)
    code = collect
    found = LayoutDrift::Snapshot.find_by(url: url)

    expect([code, found&.html, found&.verdict]).to eq([0, body.dup.force_encoding('UTF-8'), 'baseline'])
  end

  def write_ruled_page
    File.write(File.join(dir, 'ruby.yml'), <<~YAML)
      name: ruby
      url: #{url}
      selectors:
        title:
          css: "#t"
          pattern: ".+"
    YAML
  end

  def failed_expectation
    write_ruled_page
    stub_html('<html><h1 id="t">Ruby</h1></html>')
    collect
    stub_html('<html><h1 id="t"></h1></html>')
    collect
    latest.selector_results.first
  end

  it 'stores detail when an expectation fails' do
    result = failed_expectation

    expect([result['status'], result['detail']]).to eq(
      ['unexpected', 'pattern ".+" failed for 1 of 1 matches, found ""']
    )
  end

  it 'records a missing selector on the second run' do
    prepare(html)
    collect
    prepare('<html><p>gone</p></html>')
    collect

    expect([latest.verdict.include?('broke'), latest.selector_results.first['status']]).to eq([true, 'missing'])
  end

  it 'drops snapshots older than the retention count' do
    stub_const('LayoutDrift::Collector::Run::RETAIN', 2)
    first_id = collect_id
    2.times { collect }
    kept = [LayoutDrift::Snapshot.where(url: url).count, LayoutDrift::Snapshot.where(id: first_id).exists?]

    expect(kept).to eq([2, false])
  end

  it 'indexes url and captured_at' do
    prepare(html)
    collect
    keys = LayoutDrift::Snapshot.collection.indexes.map { |index| index['key'] }

    expect(keys).to include('url' => 1, 'captured_at' => -1)
  end

  def write_named(name, host, kind, query)
    File.write(File.join(dir, "#{name}.yml"), <<~YAML)
      name: #{name}
      url: https://#{host}/page
      selectors:
        target:
          #{kind}: #{query.inspect}
    YAML
  end

  def stub_named(host, body)
    stub_request(:get, "https://#{host}/robots.txt").to_return(status: 404)
    stub_request(:get, "https://#{host}/page").to_return(
      status: 200, body: body, headers: { 'Content-Type' => 'text/html' }
    )
  end

  def collect_output
    out = StringIO.new
    [described_class.call(dir, sleeper: ->(_) {}, output: out), out.string.lines.map(&:strip)]
  end

  def block_page(name, host)
    write_named(name, host, 'css', 'h1')
    stub_request(:get, "https://#{host}/robots.txt").to_return(status: 200, body: "User-agent: *\nDisallow: /\n")
  end

  def down_page(name, host)
    write_named(name, host, 'css', 'h1')
    stub_request(:get, "https://#{host}/robots.txt").to_return(status: 404)
    stub_request(:get, "https://#{host}/page").to_return(status: 404)
  end

  def add_page(name, host, kind: 'css', query: 'h1', body: '<html><h1>ok</h1></html>')
    write_named(name, host, kind, query)
    stub_named(host, body)
  end

  it 'returns 0 when a page is skipped by robots.txt and another is stored' do
    block_page('blocked', 'blocked.test')
    add_page('fine', 'fine.test')

    expect(collect_output).to eq(
      [0, ['blocked: skipped (robots.txt)', 'fine: stored (baseline)', 'stored 1, skipped 1, failed 0']]
    )
  end

  it 'returns 1 when a page fails and another is stored' do
    down_page('down', 'down.test')
    add_page('fine', 'fine.test')

    status, lines = collect_output
    result = [status, lines.last, LayoutDrift::Snapshot.where(page: 'fine').exists?]

    expect(result).to eq([1, 'stored 1, skipped 0, failed 1', true])
  end

  def counts_by_page
    %w[aaa_bad bbb_good].map { |name| LayoutDrift::Snapshot.where(page: name).count }
  end

  it 'fails only the page with a malformed XPath and stores the pages after it' do
    add_page('aaa_bad', 'bad.test', kind: 'xpath', query: '//h2[', body: '<html><h2>a</h2></html>')
    add_page('bbb_good', 'good.test')
    collect
    status, lines = collect_output

    expect([status, lines.first.split.first(2), counts_by_page]).to eq([1, ['aaa_bad:', 'failed'], [1, 2]])
  end

  it 'fails a page whose XPath returns a string instead of crashing' do
    add_page('aaa_string', 'str.test', kind: 'xpath', query: 'string(//h1)')
    add_page('bbb_good', 'good.test')
    collect_output

    expect(collect_output).to eq([1, ['aaa_string: failed (LayoutDrift::Error: xpath must return nodes: string(//h1))',
                                      'bbb_good: stored (layout unchanged)', 'stored 1, skipped 0, failed 1']])
  end
end
