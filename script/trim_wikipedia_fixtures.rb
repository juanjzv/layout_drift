# frozen_string_literal: true

require 'fileutils'

VOID = %w[area base br col embed hr img input link meta param source track wbr].freeze
SECTIONS_TO_KEEP = 3

Element = Struct.new(:name, :start, :end_pos, :parent, :attrs, :children, keyword_init: true) do
  def id
    attrs[/id="([^"]*)"/, 1]
  end

  def class_attr
    attrs[/class="([^"]*)"/, 1].to_s
  end
end

def parse(html)
  i = 0
  n = html.length
  root = Element.new(name: '#root', start: 0, end_pos: n, parent: nil, attrs: '', children: [])
  stack = [root]
  comments = []
  while i < n
    if html[i, 4] == '<!--'
      j = html.index('-->', i + 4)
      j = j ? j + 3 : n
      comments << [i, j]
      i = j
      next
    end
    if html[i] == '<' && i + 1 < n && (html[i + 1].match?(/[A-Za-z]/) || html[i + 1] == '/')
      j = i + 1
      quote = nil
      while j < n
        c = html[j]
        if quote
          quote = nil if c == quote
          j += 1
          next
        end
        if c == '"' || c == "'"
          quote = c
          j += 1
          next
        end
        if c == '>'
          j += 1
          break
        end
        j += 1
      end
      raw = html[i...j]
      if raw.start_with?('</')
        name = raw[/\A<\/\s*([A-Za-z0-9]+)/, 1].downcase
        while stack.length > 1 && stack.last.name != name
          stack.pop
        end
        if stack.length > 1 && stack.last.name == name
          stack.last.end_pos = j
          stack.pop
        end
        i = j
        next
      end
      name = raw[/\A<\s*([A-Za-z0-9]+)/, 1].downcase
      el = Element.new(name: name, start: i, end_pos: nil, parent: stack.last, attrs: raw, children: [])
      stack.last.children << el
      if name == 'script' || name == 'style'
        close = html.match(%r{</#{name}\s*>}i, j)
        el.end_pos = close ? close.end(0) : n
        i = el.end_pos
        next
      end
      if raw.end_with?('/>') || VOID.include?(name)
        el.end_pos = j
        i = j
        next
      end
      stack << el
      i = j
      next
    end
    i += 1
  end
  root.end_pos = n
  [root, comments]
end

def walk(el, &block)
  block.call(el)
  el.children.each { |child| walk(child, &block) }
end

def ranges_for(html)
  root, comments = parse(html)
  ranges = comments.dup
  walk(root) do |el|
    next if el.name == '#root' || el.end_pos.nil?

    ranges << [el.start, el.end_pos] if %w[script style link].include?(el.name)
    if el.name == 'meta' && !el.attrs.downcase.include?('charset')
      ranges << [el.start, el.end_pos]
    end
  end
  parser = nil
  walk(root) { |el| parser = el if el.name == 'div' && el.class_attr.split.include?('mw-parser-output') }
  raise 'missing mw-parser-output' unless parser

  h2s = parser.children.select { |child| child.name == 'h2' }
  kept_h2 = h2s.first(SECTIONS_TO_KEEP)
  first_h2 = h2s.first
  parser.children.each do |child|
    next if child.end_pos.nil?
    before_sections = first_h2 && child.start < first_h2.start
    heading = kept_h2.include?(child)
    ranges << [child.start, child.end_pos] unless before_sections || heading
  end

  walk(root) do |el|
    next unless el.id == 'catlinks'
    ranges << [el.start, el.end_pos]
  end

  drop_chrome(root, ranges)
  drop_infobox_rows(root, ranges)
  drop_toc_sublists(root, ranges)
  ranges
end

def drop_chrome(root, ranges)
  walk(root) do |el|
    next if el.end_pos.nil?

    ranges << [el.start, el.end_pos] if %w[p-lang p-lang-btn right-navigation catlinks].include?(el.id)
    classes = el.class_attr.split
    if classes.include?('vector-page-toolbar') || classes.include?('vector-user-links')
      ranges << [el.start, el.end_pos]
    end
  end
end

def drop_infobox_rows(root, ranges)
  walk(root) do |el|
    next unless el.name == 'table' && el.class_attr.split.include?('infobox')

    rows = el.children.flat_map { |child| child.name == 'tbody' ? child.children : [child] }
    rows.select { |row| row.name == 'tr' }.drop(12).each do |row|
      ranges << [row.start, row.end_pos]
    end
  end
end

def drop_toc_sublists(root, ranges)
  walk(root) do |el|
    next unless %w[toc vector-toc].include?(el.id)

    walk(el) do |inner|
      next unless %w[ul ol].include?(inner.name)
      next if inner.equal?(el.children.find { |child| %w[ul ol].include?(child.name) })

      ranges << [inner.start, inner.end_pos] if inner.parent.name == 'li'
    end
  end
end

def delete_ranges(html, ranges)
  merged = []
  ranges.reject { |start, finish| finish <= start }.sort.each do |start, finish|
    if merged.empty? || start > merged.last[1]
      merged << [start, finish]
    else
      merged.last[1] = [merged.last[1], finish].max
    end
  end
  out = +''
  cursor = 0
  merged.each do |start, finish|
    out << html[cursor...start]
    cursor = finish
  end
  out << html[cursor..]
  out
end

if $PROGRAM_NAME == __FILE__
  before_raw, after_raw, dest = ARGV
  unless dest
    warn 'usage: ruby script/trim_wikipedia_fixtures.rb BEFORE_RAW AFTER_RAW DEST_DIR'
    exit 2
  end
  FileUtils.mkdir_p(dest)

  {
    before_raw => File.join(dest, 'before.html'),
    after_raw => File.join(dest, 'after.html')
  }.each do |source, output|
    html = File.read(source)
    trimmed = delete_ranges(html, ranges_for(html))
    File.write(output, trimmed)
    puts "#{source} #{html.bytesize} -> #{output} #{trimmed.bytesize}"
  end
end
