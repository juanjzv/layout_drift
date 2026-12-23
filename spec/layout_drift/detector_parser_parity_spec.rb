# frozen_string_literal: true

require 'nokogiri'
require 'yaml'

RSpec.describe LayoutDrift::Detector do
  def report_for(parser, selectors, baseline, current)
    set = LayoutDrift::SelectorSet.new(name: 'parity')
    selectors.each { |name, kind, query| set.selectors.build(name: name, kind: kind, query: query) }
    described_class.new(set, parser: parser).compare(baseline, current)
  end

  def drift(parser, selectors, baseline, current)
    report = report_for(parser, selectors, baseline, current)
    rows = report.results.map { |result| [result.name, result.status, result.baseline_count, result.new_count] }
    [rows, report.diff, report.page_changed?, report.verdict]
  end

  def paired(selectors, baseline, current)
    %i[nokolexbor nokogiri].map { |parser| drift(parser, selectors, baseline, current) }
  end

  def wikipedia_drift(parser)
    root = File.join(File.expand_path('../..', __dir__), 'spec/fixtures/ruby_wikipedia')
    raw = YAML.safe_load_file(File.join(root, 'selectors.yml'))
    selectors = raw.fetch('selectors').map { |name, spec| [name.to_s, *spec.first] }
    drift(parser, selectors, File.read(File.join(root, 'before.html')), File.read(File.join(root, 'after.html')))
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

  def split_img(diff)
    rest = deep_dup(diff)
    img = rest.fetch('tags').fetch('changed').delete('img')
    rest['tags'].delete('changed') if rest['tags']['changed'].empty?
    rest.delete('tags') if rest['tags'].empty?
    [img, rest]
  end

  def deep_dup(value)
    case value
    when Hash then value.transform_values { |item| deep_dup(item) }
    when Array then value.map { |item| deep_dup(item) }
    else value
    end
  end

  def error_messages(query)
    %i[nokolexbor nokogiri].map do |parser|
      report_for(parser, [['heading', 'xpath', query]], '<h2>History</h2>', '<h2>History</h2>')
      nil
    rescue LayoutDrift::Error => e
      e.message
    end
  end

  def syntax_error_classes
    %i[nokolexbor nokogiri].map do |parser|
      report_for(parser, [['bad', 'xpath', '[[[']], '<p>a</p>', '<p>a</p>')
      nil
    rescue StandardError => e
      e.class
    end
  end

  def string_queries
    ['string(//h2)', 'concat(//h2, "x")', 'normalize-space(//h2)', '(string(//h2))', '((normalize-space(//h2)))']
  end

  def malformed
    {
      unclosed: [[%w[box css #box]], '<div id="box"><p>Hello', '<div id="box"><p>Hello<span>more'],
      stray_end: [[%w[box css #box]], '<div id="box">Hello</span></div>', '<div id="box">Hello</span><p>x</p></div>'],
      nesting: [[%w[bold css b]], '<b><i>text</b></i>', '<b><i>other</b></i>'],
      bad_attribute: [[%w[box css #bar]], '<div class=foo" id=bar>x</div>', '<div class=foo" id=bar>y</div>']
    }
  end

  def noscript_pages
    [
      '<div id="box"><noscript><img src="a" alt="pixel"></noscript><h1>Ruby</h1></div>',
      '<div id="box"><h1>Ruby</h1></div>'
    ]
  end

  def noscript_expected
    rows = [['title', 'ok', 1, 1]]
    verdict = 'page changed, selectors still match'
    lex_diff = { 'tags' => { 'removed' => { 'noscript' => 1 } } }
    noko_diff = { 'tags' => { 'removed' => { 'noscript' => 1, 'img' => 1 } }, 'depth' => -1 }
    [[rows, lex_diff, true, verdict], [rows, noko_diff, true, verdict]]
  end

  def pattern_row(parser)
    selectors = { 'title' => { 'css' => 'h1', 'pattern' => 'Ruby' } }
    set = LayoutDrift::SelectorSet.from_hash('name' => 'parity', 'selectors' => selectors)
    result = described_class.new(set, parser: parser).compare('<h1>Ruby</h1>', '<h1>Python</h1>').results.first
    [result.status, result.detail]
  end

  it 'applies a pattern the same way on both parsers' do
    rows = %i[nokolexbor nokogiri].map { |parser| pattern_row(parser) }

    expect(rows.uniq).to eq([['unexpected', 'pattern "Ruby" failed for 1 of 1 matches, found "Python"']])
  end

  it 'matches the Wikipedia selector rows and verdict on both parsers' do
    drifts = %i[nokolexbor nokogiri].map { |parser| wikipedia_drift(parser) }
    observed = drifts.map { |item| [item[0], item[2], item[3]] }

    expect(observed).to eq([[wikipedia_rows, true, 'page changed, 1 selector broke, 5 selectors changed']] * 2)
  end

  # Nokolexbor stores noscript contents as text. Nokogiri::HTML5 builds the img.
  # Each Wikipedia capture has one CentralAutoLogin pixel, so img changes from 4
  # to 8 on nokolexbor and from 5 to 9 on nokogiri. The rest of the diff matches.
  it 'counts the Wikipedia noscript image on nokogiri only' do
    lex_img, lex_rest = split_img(wikipedia_drift(:nokolexbor)[1])
    noko_img, noko_rest = split_img(wikipedia_drift(:nokogiri)[1])

    expect([lex_img, noko_img, noko_rest]).to eq([{ 'from' => 4, 'to' => 8 }, { 'from' => 5, 'to' => 9 }, lex_rest])
  end

  def expect_parity(observed, expected)
    expect(observed).to eq([expected, expected])
  end

  it 'reports a selector that is missing on the new page on both parsers' do
    observed = paired([%w[toc css #toc]], '<div id="toc">Contents</div>', '<div id="new">Contents</div>')
    expected = [[['toc', 'missing', 1, 0]], { 'ids' => { 'added' => ['new'], 'removed' => ['toc'] } },
                true, 'page changed, 1 selector broke']

    expect_parity(observed, expected)
  end

  it 'reports a selector whose match count changed on both parsers' do
    observed = paired([%w[sections xpath //h2]], '<h2>History</h2><h2>Syntax</h2>', '<h2>History</h2>')
    expected = [[['sections', 'count_changed', 2, 1]],
                { 'tags' => { 'changed' => { 'h2' => { 'from' => 2, 'to' => 1 } } } },
                true, 'page changed, 1 selector changed']

    expect_parity(observed, expected)
  end

  it 'reports a selector whose text changed on both parsers' do
    observed = paired([%w[title css h1]], '<h1 id="title">Ruby</h1>', '<h1 id="title">Ruby language</h1>')
    expected = [[['title', 'content_changed', 1, 1]], {}, false, 'layout unchanged, 1 selector changed']

    expect_parity(observed, expected)
  end

  it 'reports unclosed tags on both parsers' do
    observed = paired(*malformed.fetch(:unclosed))
    expected = [[['box', 'content_changed', 1, 1]], { 'tags' => { 'added' => { 'span' => 1 } }, 'depth' => 1 },
                true, 'page changed, 1 selector changed']

    expect_parity(observed, expected)
  end

  it 'reports a stray end tag on both parsers' do
    observed = paired(*malformed.fetch(:stray_end))
    expected = [[['box', 'content_changed', 1, 1]], { 'tags' => { 'added' => { 'p' => 1 } }, 'depth' => 1 },
                true, 'page changed, 1 selector changed']

    expect_parity(observed, expected)
  end

  it 'reports broken nesting on both parsers' do
    observed = paired(*malformed.fetch(:nesting))
    expected = [[['bold', 'content_changed', 1, 1]], {}, false, 'layout unchanged, 1 selector changed']

    expect_parity(observed, expected)
  end

  it 'reports a broken attribute on both parsers' do
    observed = paired(*malformed.fetch(:bad_attribute))
    expected = [[['box', 'content_changed', 1, 1]], {}, false, 'layout unchanged, 1 selector changed']

    expect_parity(observed, expected)
  end

  # Both backends insert head and tbody here. The nokogiri backend uses HTML5
  # because that recovery matches Nokolexbor.
  it 'counts an implied head and tbody on both parsers' do
    html = '<table><tr><td>cell</td></tr></table>'
    counts = %i[nokolexbor nokogiri].map do |parser|
      LayoutDrift::Signature.compute(html, parser: parser)['tags'].slice('head', 'tbody')
    end

    expect(counts).to eq([{ 'head' => 1, 'tbody' => 1 }, { 'head' => 1, 'tbody' => 1 }])
  end

  it 'parses an image inside noscript only with nokogiri' do
    before_html, after_html = noscript_pages
    observed = paired([%w[title css h1]], before_html, after_html)

    expect(observed).to eq(noscript_expected)
  end

  it 'rejects string-returning xpath on both parsers' do
    messages = string_queries.map { |query| error_messages(query) }

    expect(messages).to eq(string_queries.map { |query| ["xpath must return nodes: #{query}"] * 2 })
  end

  it 'rejects numeric and boolean xpath on both parsers' do
    messages = %w[count(//h2) boolean(//h2) number(//h2)].map { |query| error_messages(query) }

    expect(messages).to eq([['xpath must return nodes', 'xpath must return nodes']] * 3)
  end

  # A query the parser rejects raises that parser's syntax error class.
  it 'raises the parser syntax error for a broken xpath' do
    expect(syntax_error_classes).to eq([Nokolexbor::XPath::SyntaxError, Nokogiri::XML::XPath::SyntaxError])
  end
end
