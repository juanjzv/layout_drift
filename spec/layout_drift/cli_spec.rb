# frozen_string_literal: true

require 'open3'
require 'tmpdir'
RSpec.describe LayoutDrift::CLI do
  let(:root) { File.expand_path('../..', __dir__) }
  let(:fixture) { File.join(root, 'spec/fixtures/ruby_wikipedia') }
  let(:fixture_args) do
    %w[before.html after.html selectors.yml].map { |name| File.join(fixture, name) }
  end

  def run_cli(*args)
    run_cli_env({}, *args)
  end

  def run_cli_env(extra, *args)
    env = ENV.to_h
    env.delete('MONGODB_URL')
    env.delete('MONGODB_URI')
    Open3.capture3(env.merge(extra), Gem.ruby, '-S', 'bundle', 'exec', 'layout_drift', *args, chdir: root)
  end

  def key_lines
    [
      'page changed, 1 selector broke, 5 selectors changed',
      'title                        ok               1 -> 1',
      'toc                          missing          1 -> 0'
    ]
  end

  def rules_report
    args = %w[before.html after.html selectors_with_rules.yml].map { |name| File.join(fixture, name) }
    stdout, stderr, status = run_cli('check', *args)
    [status.exitstatus, stderr, stdout.lines.map(&:rstrip).values_at(0, 8)]
  end

  def sidebar_line
    detail = 'pattern ".+" failed for 1 of 1 matches, found ""'
    "sidebar                      unexpected       1 -> 1  #{detail}"
  end

  it 'prints the Wikipedia rules file and exits 1' do
    verdict = 'page changed, 2 selectors broke, 4 selectors changed'

    expect(rules_report).to eq([1, '', [verdict, sidebar_line]])
  end

  it 'prints the fixture report and exits 1 when a selector broke' do
    stdout, stderr, status = run_cli('check', *fixture_args)
    picked = stdout.lines.map(&:rstrip).values_at(0, 2, 3)

    expect([status.exitstatus, stderr, picked]).to eq([1, '', key_lines])
  end

  it 'exits 2 and prints one usage line when the arguments are wrong' do
    stdout, stderr, status = run_cli('check')

    expect([status.exitstatus, stdout, stderr]).to eq(
      [2, '', "usage: layout_drift check BASELINE_FILE NEW_FILE SELECTORS_FILE\n"]
    )
  end

  it 'exits 2 and prints one line when a file is missing' do
    _stdout, stderr, status = run_cli('check', File.join(fixture, 'missing.html'), *fixture_args.last(2))

    expect([status.exitstatus, stderr.lines.size]).to eq([2, 1])
  end

  it 'exits 2 when MONGODB_URI is missing' do
    stdout, stderr, status = run_cli('collect', 'pages')

    expect([status.exitstatus, stdout, stderr]).to eq([2, '', "MONGODB_URI is missing or has no database name\n"])
  end

  it 'exits 2 and hides the password when the URI has no database' do
    uri = 'mongodb://user:s3cret-password@localhost:27017'
    stdout, stderr, status = run_cli_env({ 'MONGODB_URI' => uri }, 'collect', 'pages')
    leaked = stdout.include?('s3cret-password') || stderr.include?('s3cret-password')

    expect([status.exitstatus, leaked, stderr]).to eq([2, false, "MONGODB_URI is missing or has no database name\n"])
  end

  it 'exits 2 and prints the collect usage when the directory argument is missing' do
    stdout, stderr, status = run_cli('collect')

    expect([status.exitstatus, stdout, stderr]).to eq([2, '', "usage: layout_drift collect PAGES_DIR\n"])
  end

  it 'exits 2 and prints both usage lines for an unknown command' do
    stdout, stderr, status = run_cli('nope')
    usage = "usage: layout_drift check BASELINE_FILE NEW_FILE SELECTORS_FILE\n" \
            "usage: layout_drift collect PAGES_DIR\n"

    expect([status.exitstatus, stdout, stderr]).to eq([2, '', usage])
  end

  def check_yaml(body)
    dir = Dir.mktmpdir
    base = File.join(dir, 'a.html')
    current = File.join(dir, 'b.html')
    selectors = File.join(dir, 'selectors.yml')
    File.write(base, '<h1>Ruby</h1>')
    File.write(current, '<h1>Python</h1>')
    File.write(selectors, body)
    run_cli('check', base, current, selectors)
  end

  def yaml_status(body)
    _stdout, stderr, status = check_yaml(body)
    [status.exitstatus, stderr]
  end

  it 'exits 0 when selectors changed and none broke' do
    stdout, stderr, status = check_yaml("name: n\nselectors:\n  title:\n    css: h1\n")

    expect([status.exitstatus, stderr, stdout.lines.first&.rstrip]).to eq(
      [0, '', 'layout unchanged, 1 selector changed']
    )
  end

  it 'exits 1 when a selector is missing' do
    stdout, _stderr, status = check_yaml("name: n\nselectors:\n  toc:\n    css: \"#toc\"\n")

    expect([status.exitstatus, stdout.lines.first&.rstrip]).to eq([1, 'layout unchanged, 1 selector broke'])
  end

  it 'exits 2 when a selector has an unknown key' do
    body = "name: n\nselectors:\n  toc:\n    css: h1\n    maximum: 1\n"

    expect(yaml_status(body)).to eq([2, "selector toc has unknown key maximum\n"])
  end

  it 'exits 2 when a pattern is not a valid regexp' do
    body = "name: n\nselectors:\n  title:\n    css: h1\n    pattern: \"[\"\n"

    expect(yaml_status(body)).to eq([2, "selector title pattern is not a valid regex\n"])
  end

  it 'exits 2 when a pattern has unbalanced parentheses' do
    body = "name: n\nselectors:\n  title:\n    css: h1\n    pattern: 'a)|(?:b'\n"

    expect(yaml_status(body)).to eq([2, "selector title pattern is not a valid regex\n"])
  end

  it 'exits 2 when min is greater than max' do
    body = "name: n\nselectors:\n  title:\n    css: h1\n    min: 4\n    max: 1\n"

    expect(yaml_status(body)).to eq([2, "selector title min is greater than max\n"])
  end

  it 'exits 2 when min is not a whole number' do
    body = "name: n\nselectors:\n  title:\n    css: h1\n    min: 1.5\n"

    expect(yaml_status(body)).to eq([2, "selector title min is not a whole number >= 0\n"])
  end

  it 'exits 2 when min is negative' do
    body = "name: n\nselectors:\n  title:\n    css: h1\n    min: -1\n"

    expect(yaml_status(body)).to eq([2, "selector title min is not a whole number >= 0\n"])
  end

  def slow_pattern_check
    dir = Dir.mktmpdir
    html = File.join(dir, 'slow.html')
    selectors = File.join(dir, 'selectors.yml')
    File.write(html, "<p>#{'a' * 50_000}x</p>")
    File.write(selectors, "name: n\nselectors:\n  body:\n    css: p\n    pattern: '^a*b?a*()\\1$'\n")
    run_cli('check', html, html, selectors)
  end

  it 'exits 2 when a pattern match times out' do
    _stdout, stderr, status = slow_pattern_check

    expect([status.exitstatus, stderr]).to eq([2, "selector body pattern timed out\n"])
  end

  it 'exits 2 when a pattern is not a string' do
    body = "name: n\nselectors:\n  title:\n    css: h1\n    pattern: 1\n"

    expect(yaml_status(body)).to eq([2, "selector title pattern is not a string\n"])
  end

  def detail_line
    detail = 'pattern "Ruby" failed for 1 of 1 matches, found "Python"'
    "title                        unexpected       1 -> 1  #{detail}"
  end

  it 'prints expectation detail after the counts' do
    stdout, _stderr, status = check_yaml("name: n\nselectors:\n  title:\n    css: h1\n    pattern: Ruby\n")

    expect([status.exitstatus, stdout.lines[2]&.rstrip]).to eq([1, detail_line])
  end

  it 'exits 2 with a message, without crashing, when an XPath selector returns a string' do
    selectors = File.join(Dir.mktmpdir, 'selectors.yml')
    File.write(selectors, %(name: bad\nselectors:\n  heading:\n    xpath: "string(//h2)"\n))
    stdout, stderr, status = run_cli('check', fixture_args[0], fixture_args[1], selectors)
    expect([status.exitstatus, stdout, stderr]).to eq([2, '', "xpath must return nodes: string(//h2)\n"])
  end
end
