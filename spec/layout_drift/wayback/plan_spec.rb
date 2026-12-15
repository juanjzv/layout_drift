# frozen_string_literal: true

RSpec.describe LayoutDrift::Wayback::Plan do
  def row(timestamp, status: '200', type: 'text/html', original: 'https://other.test/x')
    [timestamp, original, status, type]
  end

  def plan(rows)
    described_class.build('https://example.test/a', rows)
  end

  it 'keeps the earliest timestamp in a week' do
    result = plan([row('20260906120000'), row('20260902120000')])

    expect(result.captures.map(&:timestamp)).to eq(['20260902120000'])
  end

  it 'records a week with no kept row as a gap' do
    result = plan([row('20260902120000')])
    gaps = LayoutDrift::Wayback::Calendar.weeks - ['2026-W36']

    expect([result.captures.map(&:week), result.gaps]).to eq([['2026-W36'], gaps])
  end

  it 'drops revisit rows and rows that are not status 200' do
    rows = [row('20260902120000', type: 'warc/revisit'), row('20260903120000', status: '404'), row('20260906120000')]

    expect(plan(rows).captures.map(&:timestamp)).to eq(['20260906120000'])
  end

  it 'drops a capture dated before the window' do
    result = plan([row('20260831120000'), row('20260902120000')])

    expect(result.captures.map(&:timestamp)).to eq(['20260902120000'])
  end

  it 'builds the archive url from the page url' do
    result = plan([row('20260902120000', original: 'https://other.test/nope')])
    url = 'https://web.archive.org/web/20260902120000id_/https://example.test/a'

    expect(result.captures.first.wayback_url).to eq(url)
  end
end
