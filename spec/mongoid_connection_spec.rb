# frozen_string_literal: true

RSpec.describe 'Mongoid', :mongo do
  it 'answers a ping' do
    result = Mongoid.default_client.database.command(ping: 1)
    expect(result.ok?).to be(true)
  end

  it 'round trips a marker' do
    saved = ProbeDocument.create!(marker: 'anchor')
    found = ProbeDocument.find(saved.id)

    expect([found.marker, found.id]).to eq(['anchor', saved.id])
  end
end
