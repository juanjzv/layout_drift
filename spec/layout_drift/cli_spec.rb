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
    env = ENV.to_h
    env.delete('MONGODB_URL')
    Open3.capture3(env, Gem.ruby, '-S', 'bundle', 'exec', 'layout_drift', *args, chdir: root)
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

  it 'exits 2 with a message, without crashing, when an XPath selector returns a string' do
    selectors = File.join(Dir.mktmpdir, 'selectors.yml')
    File.write(selectors, %(name: bad\nselectors:\n  heading:\n    xpath: "string(//h2)"\n))
    stdout, stderr, status = run_cli('check', fixture_args[0], fixture_args[1], selectors)
    expect([status.exitstatus, stdout, stderr]).to eq([2, '', "xpath must return nodes: string(//h2)\n"])
  end
end
