# frozen_string_literal: true

RSpec.describe LayoutDrift::Snapshot, :mongo do
  let(:captured_at) { Time.utc(2024, 6, 3, 0, 12, 57) }
  let(:html) { '<h1 id="title">Ruby</h1>' }

  def snapshot_value(snapshot)
    [snapshot.url, snapshot.html, snapshot.signature, snapshot.captured_at.utc.to_i]
  end

  it 'reloads the html, the signature, and the capture time' do
    saved = described_class.capture(url: 'https://example.test/ruby', html: html, captured_at: captured_at)
    saved.save!
    found = described_class.find(saved.id)

    expect(snapshot_value(found)).to eq(snapshot_value(saved))
  end
end
