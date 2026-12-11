# frozen_string_literal: true

class ProbeDocument
  include Mongoid::Document

  field :marker, type: String
end
