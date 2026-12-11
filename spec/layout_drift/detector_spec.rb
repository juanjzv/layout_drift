# frozen_string_literal: true

require 'yaml'

RSpec.describe LayoutDrift::Detector do
  # The HTML strings in the status examples are synthetic. They are not fixtures.

  def report_for(selectors, baseline, current, parser: :nokolexbor)
    set = LayoutDrift::SelectorSet.new(name: 'synthetic')
    selectors.each { |name, kind, query| set.selectors.build(name: name, kind: kind, query: query) }
    described_class.new(set, parser: parser).compare(baseline, current)
  end

  def observed(report)
    [report.results.map(&:status), report.page_changed?, report.verdict]
  end

  it 'rejects an unknown parser name' do
    set = LayoutDrift::SelectorSet.new(name: 'synthetic')

    expect { described_class.new(set, parser: :libxml) }.to raise_error(
      LayoutDrift::Error, 'unknown parser :libxml'
    )
  end

  it 'compares with nokogiri when that parser is selected' do
    report = report_for([%w[title css h1]], '<h1>Ruby</h1>', '<h1>Ruby language</h1>', parser: :nokogiri)
    result = report.results.first
    observed = [result.status, result.baseline_count, result.new_count, report.verdict]

    expect(observed).to eq(['content_changed', 1, 1, 'layout unchanged, 1 selector broke'])
  end

  it 'marks a selector ok when the text differs only by whitespace' do
    report = report_for([%w[title css h1]], '<h1>Ruby</h1>', "<h1>\n  Ruby\n</h1>")

    expect(observed(report)).to eq([['ok'], false, 'layout unchanged'])
  end

  it 'marks a selector missing when the new page has no match' do
    report = report_for([%w[toc css #toc]], '<div id="toc">Contents</div>', '<div id="vector-toc">Contents</div>')
    result = report.results.first

    expect([result.status, result.baseline_count, result.new_count, report.verdict]).to eq(
      ['missing', 1, 0, 'page changed, 1 selector broke']
    )
  end

  it 'marks a selector missing when the baseline has no match either' do
    report = report_for([%w[gone css #gone]], '<h1>Ruby</h1>', '<h1>Ruby</h1>')

    expect(observed(report)).to eq([['missing'], false, 'layout unchanged, 1 selector broke'])
  end

  it 'marks a selector count_changed when both pages match a different number of nodes' do
    report = report_for([%w[sections xpath //h2]], '<h2>History</h2><h2>Syntax</h2>', '<h2>History</h2>')
    result = report.results.first

    expect([result.status, result.baseline_count, result.new_count]).to eq(['count_changed', 2, 1])
  end

  it 'marks a selector content_changed when the normalized text differs' do
    report = report_for([%w[title css h1]], '<h1 id="title">Ruby</h1>', '<h1 id="title">Ruby  language</h1>')

    expect(observed(report)).to eq([['content_changed'], false, 'layout unchanged, 1 selector broke'])
  end

  it 'says the page changed when the structure differs and every selector still matches' do
    report = report_for([%w[title css h1]], '<h1>Ruby</h1><div id="old"></div>', '<h1>Ruby</h1><div id="new"></div>')

    expect(observed(report)).to eq([['ok'], true, 'page changed, selectors still match'])
  end

  context 'with the Wikipedia captures' do
    let(:fixture) { File.join(File.expand_path('../..', __dir__), 'spec/fixtures/ruby_wikipedia') }

    def wikipedia_set
      raw = YAML.safe_load_file(File.join(fixture, 'selectors.yml'))
      set = LayoutDrift::SelectorSet.new(name: raw.fetch('name'))
      raw.fetch('selectors').each { |name, spec| add_selector(set, name, spec) }
      set
    end

    def add_selector(set, name, spec)
      kind, query = spec.first
      set.selectors.build(name: name, kind: kind, query: query)
    end

    def wikipedia_report
      described_class.new(wikipedia_set).compare(fixture_html('before.html'), fixture_html('after.html'))
    end

    def fixture_html(name)
      File.read(File.join(fixture, name))
    end

    def wikipedia_rows
      [
        ['title', 'ok', 1, 1],
        ['toc', 'missing', 1, 0],
        ['infobox', 'content_changed', 1, 1],
        ['lead', 'content_changed', 2, 2],
        ['section_headings', 'count_changed', 4, 3],
        ['section_headings_xpath', 'content_changed', 3, 3],
        ['sidebar', 'content_changed', 1, 1]
      ]
    end

    it 'shows that the Vector skin change broke selectors and left the title matching' do
      report = wikipedia_report
      rows = report.results.map { |result| [result.name, result.status, result.baseline_count, result.new_count] }
      observed = [report.page_changed?, report.verdict, rows]

      expect(observed).to eq([true, 'page changed, 6 selectors broke', wikipedia_rows])
    end

    it 'reads trimmed captures with no Wayback toolbar' do
      files = %w[before.html after.html].map { |name| File.read(File.join(fixture, name)) }
      toolbar = files.any? { |html| html.include?('wm-ipp') || html.include?('archive.org/static') }

      expect([toolbar, files.map(&:bytesize)]).to eq([false, [24_660, 28_406]])
    end
  end
end
