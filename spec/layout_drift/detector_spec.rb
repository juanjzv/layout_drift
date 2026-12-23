# frozen_string_literal: true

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

    expect(observed).to eq(['content_changed', 1, 1, 'layout unchanged, 1 selector changed'])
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

    expect(observed(report)).to eq([['content_changed'], false, 'layout unchanged, 1 selector changed'])
  end

  it 'says the page changed when the structure differs and every selector still matches' do
    report = report_for([%w[title css h1]], '<h1>Ruby</h1><div id="old"></div>', '<h1>Ruby</h1><div id="new"></div>')

    expect(observed(report)).to eq([['ok'], true, 'page changed, selectors still match'])
  end

  context 'with the Wikipedia captures' do
    let(:fixture) { File.join(File.expand_path('../..', __dir__), 'spec/fixtures/ruby_wikipedia') }

    def wikipedia_set
      LayoutDrift::SelectorSet.from_file(File.join(fixture, 'selectors.yml'))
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

      expect(observed).to eq([true, 'page changed, 1 selector broke, 5 selectors changed', wikipedia_rows])
    end

    it 'reads trimmed captures with no Wayback toolbar' do
      files = %w[before.html after.html].map { |name| File.read(File.join(fixture, name)) }
      toolbar = files.any? { |html| html.include?('wm-ipp') || html.include?('archive.org/static') }

      expect([toolbar, files.map(&:bytesize)]).to eq([false, [24_660, 28_406]])
    end
  end

  def ruled_report(selectors, baseline, current)
    set = LayoutDrift::SelectorSet.from_hash('name' => 'rules', 'selectors' => selectors)
    described_class.new(set).compare(baseline, current)
  end

  def buckets(report)
    result = report.results.first
    [result.status, report.changed.length, report.broken.length, result.detail]
  end

  def pattern_detail(pattern, failed, total, found)
    %(pattern "#{pattern}" failed for #{failed} of #{total} matches, found "#{found}")
  end

  def li_rules(extra)
    { 'item' => { 'css' => 'li' }.merge(extra) }
  end

  it 'is ok when the count and the normalized text stay the same' do
    report = report_for([%w[title css h1]], '<h1>Ruby</h1>', '<h1>Ruby</h1>')

    expect(buckets(report)).to eq(['ok', 0, 0, nil])
  end

  it 'marks 0 to N as count_changed' do
    report = report_for([%w[toc css #toc]], '<h1>Ruby</h1>', '<div id="toc">T</div>')

    expect(buckets(report)).to eq(['count_changed', 1, 0, nil])
  end

  it 'counts a count change as changed' do
    report = report_for([%w[sections xpath //h2]], '<h2>A</h2><h2>B</h2>', '<h2>A</h2>')

    expect(buckets(report)).to eq(['count_changed', 1, 0, nil])
  end

  it 'counts a content change as changed' do
    report = report_for([%w[title css h1]], '<h1>Ruby</h1>', '<h1>Python</h1>')

    expect(buckets(report)).to eq(['content_changed', 1, 0, nil])
  end

  it 'is missing when the new page has no match even with a minimum above zero' do
    rules = { 'toc' => { 'css' => '#toc', 'min' => 3, 'pattern' => '.+' } }
    report = ruled_report(rules, '<div id="toc">T</div>', '<h1>Ruby</h1>')

    expect(buckets(report)).to eq(['missing', 0, 1, nil])
  end

  it 'is unexpected when the count holds and the text misses the pattern' do
    rules = { 'title' => { 'css' => 'h1', 'pattern' => 'Ruby' } }
    report = ruled_report(rules, '<h1>Ruby</h1>', '<h1></h1>')

    expect(buckets(report)).to eq(['unexpected', 0, 1, pattern_detail('Ruby', 1, 1, '')])
  end

  it 'rejects a pattern that matches only part of the text' do
    rules = { 'title' => { 'css' => 'h1', 'pattern' => 'Rub' } }
    report = ruled_report(rules, '<h1>Ruby</h1>', '<h1>Ruby</h1>')

    expect(buckets(report)).to eq(['unexpected', 0, 1, pattern_detail('Rub', 1, 1, 'Ruby')])
  end

  it 'raises an error when a pattern match times out' do
    rules = { 'body' => { 'css' => 'p', 'pattern' => '^a*b?a*()\\1$' } }
    html = "<p>#{'a' * 50_000}x</p>"

    expect { ruled_report(rules, html, html) }.to raise_error(LayoutDrift::Error, 'selector body pattern timed out')
  end

  it 'requires the pattern to fit every match' do
    rules = { 'body' => { 'css' => 'p', 'pattern' => 'Ruby' } }
    report = ruled_report(rules, '<p>Ruby</p><p>Ruby</p>', '<p>Ruby</p><p>Python</p>')

    expect(buckets(report)).to eq(['unexpected', 0, 1, pattern_detail('Ruby', 1, 2, 'Python')])
  end

  it 'matches a pattern against normalized text' do
    rules = { 'title' => { 'css' => 'h1', 'pattern' => 'Ruby' } }
    report = ruled_report(rules, "<h1>\n Ruby \n</h1>", "<h1>\n Ruby \n</h1>")

    expect(buckets(report)).to eq(['ok', 0, 0, nil])
  end

  it 'shortens a long pattern mismatch' do
    html = "<p>#{'b' * 41}</p>"
    report = ruled_report({ 'body' => { 'css' => 'p', 'pattern' => '\d+' } }, html, html)

    expect(buckets(report)).to eq(['unexpected', 0, 1, pattern_detail('\d+', 1, 1, "#{'b' * 40}...")])
  end

  it 'names a minimum that the new page misses' do
    report = ruled_report(li_rules('min' => 3), '<ul><li>A</li></ul>', '<ul><li>A</li></ul>')

    expect(buckets(report)).to eq(['unexpected', 0, 1, 'min 3 failed, found 1 matches'])
  end

  it 'names a maximum that the new page exceeds' do
    html = '<ul><li>A</li><li>B</li></ul>'
    report = ruled_report(li_rules('max' => 1), html, html)

    expect(buckets(report)).to eq(['unexpected', 0, 1, 'max 1 failed, found 2 matches'])
  end

  it 'reports the minimum before the pattern when both fail' do
    report = ruled_report(li_rules('min' => 3, 'pattern' => 'ZZ'), '<ul><li>A</li></ul>', '<ul><li>A</li></ul>')

    expect(buckets(report)).to eq(['unexpected', 0, 1, 'min 3 failed, found 1 matches'])
  end

  it 'reports the maximum before the pattern when both fail' do
    html = '<ul><li>A</li><li>B</li></ul>'
    report = ruled_report(li_rules('max' => 1, 'pattern' => 'ZZ'), html, html)

    expect(buckets(report)).to eq(['unexpected', 0, 1, 'max 1 failed, found 2 matches'])
  end

  it 'stays ok when the text and the expectations match' do
    rules = { 'title' => { 'css' => 'h1', 'min' => 1, 'max' => 1, 'pattern' => 'Ruby' } }
    report = ruled_report(rules, '<h1>Ruby</h1>', '<h1>Ruby</h1>')

    expect(buckets(report)).to eq(['ok', 0, 0, nil])
  end

  it 'keeps a content change when the pattern matches' do
    rules = { 'title' => { 'css' => 'h1', 'pattern' => 'Ruby.*' } }
    report = ruled_report(rules, '<h1>Ruby</h1>', '<h1>Ruby language</h1>')

    expect(buckets(report)).to eq(['content_changed', 1, 0, nil])
  end

  it 'keeps a count change when the counts stay inside min and max' do
    report = ruled_report(li_rules('min' => 1, 'max' => 5), '<ul><li>A</li></ul>', '<ul><li>A</li><li>B</li></ul>')

    expect(buckets(report)).to eq(['count_changed', 1, 0, nil])
  end

  it 'counts a drop to zero as a change when min is 0' do
    rules = { 'toc' => { 'css' => '#toc', 'min' => 0, 'pattern' => '.+' } }
    report = ruled_report(rules, '<div id="toc">T</div>', '<h1>Ruby</h1>')

    expect(buckets(report)).to eq(['count_changed', 1, 0, nil])
  end

  it 'stays ok when min is 0 and both pages have no match' do
    rules = { 'toc' => { 'css' => '#toc', 'min' => 0, 'pattern' => '.+' } }
    report = ruled_report(rules, '<h1>Ruby</h1>', '<h1>Ruby</h1>')

    expect(buckets(report)).to eq(['ok', 0, 0, nil])
  end

  it 'is unexpected when new matches fail a pattern' do
    rules = { 'toc' => { 'css' => '#toc', 'pattern' => 'Z' } }
    report = ruled_report(rules, '<h1>Ruby</h1>', '<div id="toc">T</div>')

    expect(buckets(report)).to eq(['unexpected', 0, 1, pattern_detail('Z', 1, 1, 'T')])
  end

  it 'says the layout is unchanged when nothing broke or changed' do
    report = report_for([%w[title css h1]], '<h1>Ruby</h1>', '<h1>Ruby</h1>')

    expect(report.verdict).to eq('layout unchanged')
  end

  it 'counts several changed selectors in the verdict' do
    report = report_for([%w[a css h1], %w[b css h2]], '<h1>A</h1><h2>B</h2>', '<h1>A2</h1><h2>B2</h2>')

    expect(report.verdict).to eq('layout unchanged, 2 selectors changed')
  end

  it 'lists broken selectors before changed selectors' do
    report = report_for([%w[title css h1], %w[gone css #gone]], '<h1>Ruby</h1>', '<h1>Python</h1>')

    expect(report.verdict).to eq('layout unchanged, 1 selector broke, 1 selector changed')
  end

  it 'says the page changed when selectors broke and changed' do
    baseline = '<h1>Ruby</h1><div id="toc">T</div>'
    current = '<h1>Python</h1><div id="new">T</div>'
    report = report_for([%w[title css h1], %w[toc css #toc]], baseline, current)

    expect(report.verdict).to eq('page changed, 1 selector broke, 1 selector changed')
  end

  it 'uses the plural when several selectors broke' do
    report = report_for([%w[a css #a], %w[b css #b]], '<h1>Ruby</h1>', '<h1>Ruby</h1>')

    expect(report.verdict).to eq('layout unchanged, 2 selectors broke')
  end

  it 'says the page changed when only counts changed' do
    report = report_for([%w[sections xpath //h2]], '<h2>History</h2><h2>Syntax</h2>', '<h2>History</h2>')

    expect(report.verdict).to eq('page changed, 1 selector changed')
  end
end
