# frozen_string_literal: true

require 'open3'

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
