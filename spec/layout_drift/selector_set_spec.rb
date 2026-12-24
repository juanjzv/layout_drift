# frozen_string_literal: true

require 'open3'
require 'tmpdir'

RSpec.describe LayoutDrift::SelectorSet do
  def bare_script
    <<~RUBY
      require './lib/layout_drift'
      set = LayoutDrift::SelectorSet.new(name: 'example')
      set.selectors.build(name: 'title', kind: 'css', query: 'h1')
      selector = set.selectors.first
      puts [set.persisted?, selector.name, selector.kind, selector.query].join(' ')
    RUBY
  end

  def bare_ruby(script)
    root = File.expand_path('../..', __dir__)
    env = ENV.to_h
    env.delete('MONGODB_URL')
    Open3.capture3(env, Gem.ruby, '-S', 'bundle', 'exec', 'ruby', '-e', script, chdir: root)
  end

  it 'builds embedded selectors in a process with no Mongoid client' do
    stdout, stderr, status = bare_ruby(bare_script)

    expect([status.exitstatus, stdout, stderr]).to eq([0, "false title css h1\n", ''])
  end

  def selector_rows(set)
    set.selectors.map { |selector| [selector.name, selector.kind, selector.query] }
  end

  def write_yaml(text)
    path = File.join(Dir.mktmpdir, 'selectors.yml')
    File.write(path, text)
    path
  end

  def yaml_error(text)
    described_class.from_file(write_yaml(text))
    nil
  rescue LayoutDrift::Error => e
    e.message
  end

  def sample_yaml
    "name: example\nurl: https://example.com\nselectors:\n  title:\n    css: h1\n  sections:\n    xpath: \"//h2\"\n"
  end

  it 'loads css and xpath selectors from a file and ignores extra keys' do
    set = described_class.from_file(write_yaml(sample_yaml))

    expect([set.name, selector_rows(set)]).to eq(['example', [['title', 'css', 'h1'], ['sections', 'xpath', '//h2']]])
  end

  it 'rejects a selectors file that is not a mapping' do
    expect(yaml_error("- a\n")).to eq('selectors file must be a mapping')
  end

  it 'rejects selectors that are not a mapping' do
    expect(yaml_error("name: n\nselectors:\n- a\n")).to eq('selectors must be a mapping')
  end

  it 'rejects a selectors file without name and selectors' do
    expect(yaml_error("name: only\n")).to eq('selectors file needs name and selectors')
  end

  it 'rejects a selector that is not a mapping' do
    expect(yaml_error("name: n\nselectors:\n  title: h1\n")).to eq('selector title must be a mapping')
  end

  it 'rejects a selector with two queries' do
    text = "name: n\nselectors:\n  title:\n    css: h1\n    xpath: \"//h1\"\n"

    expect(yaml_error(text)).to eq('selector title needs one css or xpath query')
  end

  it 'rejects a selector key the file does not allow' do
    text = "name: n\nselectors:\n  title:\n    text: h1\n"

    expect(yaml_error(text)).to eq('selector title has unknown key text')
  end

  def expectation_of(text)
    selector = described_class.from_file(write_yaml(text)).selectors.first
    [selector.min, selector.max, selector.pattern]
  end

  it 'loads a selector that sets no expectations' do
    expect(expectation_of(sample_yaml)).to eq([nil, nil, nil])
  end

  it 'keeps a minimum of zero' do
    text = "name: n\nselectors:\n  title:\n    css: h1\n    min: 0\n"

    expect(expectation_of(text)).to eq([0, nil, nil])
  end

  it 'loads min, max, and pattern' do
    text = "name: n\nselectors:\n  title:\n    css: h1\n    min: 1\n    max: 2\n    pattern: Ruby\n"

    expect(expectation_of(text)).to eq([1, 2, 'Ruby'])
  end

  it 'rejects an unknown key beside a query' do
    text = "name: n\nselectors:\n  toc:\n    css: \"#toc\"\n    maximum: 1\n"

    expect(yaml_error(text)).to eq('selector toc has unknown key maximum')
  end

  it 'rejects a minimum that is not a whole number' do
    text = "name: n\nselectors:\n  title:\n    css: h1\n    min: 1.5\n"

    expect(yaml_error(text)).to eq('selector title min is not a whole number >= 0')
  end

  it 'rejects a negative minimum' do
    text = "name: n\nselectors:\n  title:\n    css: h1\n    min: -1\n"

    expect(yaml_error(text)).to eq('selector title min is not a whole number >= 0')
  end

  it 'rejects a maximum that is not a whole number' do
    text = "name: n\nselectors:\n  title:\n    css: h1\n    max: 1.5\n"

    expect(yaml_error(text)).to eq('selector title max is not a whole number >= 0')
  end

  it 'rejects a minimum greater than the maximum' do
    text = "name: n\nselectors:\n  title:\n    css: h1\n    min: 4\n    max: 1\n"

    expect(yaml_error(text)).to eq('selector title min is greater than max')
  end

  it 'rejects a pattern that is not a string' do
    text = "name: n\nselectors:\n  title:\n    css: h1\n    pattern: 1\n"

    expect(yaml_error(text)).to eq('selector title pattern is not a string')
  end

  it 'rejects a pattern that is not a valid regexp' do
    text = "name: n\nselectors:\n  title:\n    css: h1\n    pattern: \"[\"\n"

    expect(yaml_error(text)).to eq('selector title pattern is not a valid regex')
  end

  it 'rejects a pattern with unbalanced parentheses that would escape the anchors' do
    text = "name: n\nselectors:\n  title:\n    css: h1\n    pattern: 'a)|(?:b'\n"

    expect(yaml_error(text)).to eq('selector title pattern is not a valid regex')
  end

  def save_selector_set
    saved = described_class.create!(name: 'ruby wikipedia')
    saved.selectors.create!(name: 'title', kind: 'css', query: '#firstHeading')
    saved.selectors.create!(name: 'sections', kind: 'xpath', query: '//h2')
    saved
  end

  it 'reloads embedded selectors', :mongo do
    found = described_class.find(save_selector_set.id)
    expected = [['title', 'css', '#firstHeading'], ['sections', 'xpath', '//h2']]

    expect(selector_rows(found)).to eq(expected)
  end
end
