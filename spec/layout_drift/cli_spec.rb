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
      'page changed, 6 selectors broke',
      'title                        ok               1 -> 1',
      'toc                          missing          1 -> 0'
    ]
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

  it 'exits 2 with a message, without crashing, when an XPath selector returns a string' do
    selectors = File.join(Dir.mktmpdir, 'selectors.yml')
    File.write(selectors, %(name: bad\nselectors:\n  heading:\n    xpath: "string(//h2)"\n))
    stdout, stderr, status = run_cli('check', fixture_args[0], fixture_args[1], selectors)
    expect([status.exitstatus, stdout, stderr]).to eq([2, '', "xpath must return nodes: string(//h2)\n"])
  end
end
