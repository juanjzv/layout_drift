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
end
