# frozen_string_literal: true

RSpec.describe LayoutDrift::Signature do
  # The HTML strings in this file are synthetic. They are not fixtures.

  def signature_for(html)
    described_class.compute(html)
  end

  it 'rejects an unknown parser name' do
    expect { described_class.compute('<p>a</p>', parser: :libxml) }.to raise_error(
      LayoutDrift::Error, 'unknown parser :libxml'
    )
  end

  it 'counts tags, sorted ids, and the deepest element' do
    flat = signature_for('<p id="b">One</p>')
    nested = signature_for('<p id="b">One</p><div id="a"><span>Two</span></div>')

    expect([nested['tags'].slice('p', 'div', 'span'), nested['ids'], nested['depth'] > flat['depth']]).to eq(
      [{ 'p' => 1, 'div' => 1, 'span' => 1 }, %w[a b], true]
    )
  end

  it 'returns an empty diff when the structure matches' do
    html = '<p id="a">Same</p>'

    expect(described_class.diff(signature_for(html), signature_for(html))).to eq({})
  end

  it 'reports ids that were added or removed and the depth delta' do
    old_signature = signature_for('<p id="old">One</p>')
    new_signature = signature_for('<div id="new"><p>One</p><p>Two</p></div>')
    diff = described_class.diff(old_signature, new_signature)

    expect([diff['ids'], diff['depth']]).to eq([{ 'added' => ['new'], 'removed' => ['old'] }, 1])
  end

  it 'reports tag counts that were added or changed' do
    old_signature = signature_for('<p id="old">One</p>')
    new_signature = signature_for('<div id="new"><p>One</p><p>Two</p></div>')
    tags = described_class.diff(old_signature, new_signature)['tags']

    expect([tags.dig('added', 'div'), tags.dig('changed', 'p')]).to eq([1, { 'from' => 1, 'to' => 2 }])
  end
end
