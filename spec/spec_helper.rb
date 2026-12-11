# frozen_string_literal: true

require 'layout_drift'

mongodb_host = ENV.fetch('MONGODB_URL', 'localhost:27017')
mongodb_host = 'localhost:27017' if mongodb_host.empty?

Mongoid.load_configuration(
  clients: {
    default: {
      hosts: [mongodb_host],
      database: 'layout_drift_test',
      options: { server_selection_timeout: 5 }
    }
  }
)

require_relative 'support/probe_document'

RSpec.configure do |config|
  config.before(:each, :mongo) { Mongoid.purge! }
end
