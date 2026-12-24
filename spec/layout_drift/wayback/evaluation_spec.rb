# frozen_string_literal: true

require 'stringio'
require 'tmpdir'

RSpec.describe LayoutDrift::Wayback::Evaluation do
  def left_html
    '<html><h1>One</h1></html>'
  end

  def right_html
    '<html><h1>Two</h1></html>'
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

  def capture_entry(timestamp, excluded)
    {
      'url' => 'https://example.test/a',
      'timestamp' => timestamp,
      'wayback_url' => "https://web.archive.org/web/#{timestamp}id_/https://example.test/a",
      'status' => 200,
      'byte_size' => excluded ? 4 : 20,
      'sha256' => excluded ? nil : 'abc',
      'week' => '2026-W36',
      'excluded' => excluded
    }
  end

  def capture_entries
    [
      capture_entry('20260902000000', nil),
      capture_entry('20260910000000', 'too small'),
      capture_entry('20260920000000', nil)
    ]
  end

  def manifest
    {
      'page' => 'sample',
      'url' => 'https://example.test/a',
      'from' => '20260901',
      'to' => '20261210',
      'weeks' => LayoutDrift::Wayback::Calendar.weeks,
      'gaps' => ['2026-W40'],
      'captures_found' => 3,
      'captures' => capture_entries
    }
  end

  def write_capture(dir, timestamp, body)
    File.write(File.join(dir, 'sample', "#{timestamp}.html"), body)
  end

  def build_tree
    root = Dir.mktmpdir
    pages = File.join(root, 'pages')
    captures = File.join(root, 'captures')
    write_tree(pages, captures)
    { pages: pages, captures: captures, results: File.join(root, 'results') }
  end

  def write_tree(pages, captures)
    FileUtils.mkdir_p(pages)
    FileUtils.mkdir_p(File.join(captures, 'sample'))
    File.write(File.join(pages, 'sample.yml'), page_yaml)
    write_capture(captures, '20260902000000', left_html)
    write_capture(captures, '20260920000000', right_html)
    File.write(File.join(captures, 'sample', 'captures.json'), JSON.pretty_generate(manifest))
  end

  def run_eval(tree)
    described_class.run(tree[:pages], tree[:captures], tree[:results], output: StringIO.new)
  end

  def read_json(tree, name)
    JSON.parse(File.read(File.join(tree[:results], name)))
  end

  def sample_report
    set = LayoutDrift::SelectorSet.from_hash('name' => 'sample', 'selectors' => { 'title' => { 'css' => 'h1' } })
    LayoutDrift::Detector.new(set).compare(left_html, right_html)
  end

  def selector_view(report)
    report.results.map do |result|
      { 'name' => result.name, 'status' => result.status,
        'baseline_count' => result.baseline_count, 'new_count' => result.new_count }
    end
  end

  def comparison_view(payload)
    row = payload['comparisons'].first
    [row['verdict'], row['page_changed'], row['selectors'], row['diff_summary']]
  end

  def expected_view
    report = sample_report
    [report.verdict, report.page_changed?, selector_view(report), LayoutDrift::PlainText.render(report)]
  end

  def endpoint_facts(tree)
    payload = read_json(tree, 'sample.json')
    lines = File.read(File.join(tree[:results], 'summary.csv')).lines.map(&:chomp)
    pairs = payload['comparisons'].map { |row| [row['baseline_timestamp'], row['new_timestamp']] }
    [pairs, lines[0], lines[1].split(',')[0, 3]]
  end

  it 'writes the verdict, selector counts, and plain text diff' do
    tree = build_tree
    run_eval(tree)

    expect(comparison_view(read_json(tree, 'sample.json'))).to eq(expected_view)
  end

  it 'does not use an excluded capture as an endpoint' do
    tree = build_tree
    run_eval(tree)

    expect(endpoint_facts(tree)).to eq(expected_endpoints)
  end

  def summary_counts(tree)
    page = read_json(tree, 'summary.json').fetch('pages').first
    [page['changed_count'], page['broken_comparison_count'], page['changed_comparison_count']]
  end

  def pattern_page_yaml
    page_yaml.sub("css: h1\n", "css: h1\n    pattern: One\n")
  end

  def pattern_tree
    tree = build_tree
    File.write(File.join(tree[:pages], 'sample.yml'), pattern_page_yaml)
    tree
  end

  it 'counts a content change as changed and not broken' do
    tree = build_tree
    run_eval(tree)

    expect(summary_counts(tree)).to eq([0, 0, 1])
  end

  it 'appends the changed selector count to the csv row as changed_selector_count' do
    tree = build_tree
    run_eval(tree)
    line = File.read(File.join(tree[:results], 'summary.csv')).lines.last.chomp

    expect(line).to end_with('false,0,1')
  end

  it 'counts a failed pattern as broken' do
    tree = pattern_tree
    run_eval(tree)

    expect(summary_counts(tree)).to eq([0, 1, 0])
  end

  it 'writes pattern detail on a failed expectation' do
    tree = pattern_tree
    run_eval(tree)
    detail = read_json(tree, 'sample.json').fetch('comparisons').first.fetch('selectors').first['detail']

    expect(detail).to eq('pattern "One" failed for 1 of 1 matches, found "Two"')
  end

  def expected_endpoints
    [
      [%w[20260902000000 20260920000000]],
      'page,baseline_timestamp,new_timestamp,verdict,page_changed,broken_count,changed_selector_count',
      %w[sample 20260902000000 20260920000000]
    ]
  end
end
