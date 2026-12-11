# frozen_string_literal: true

require 'rspec/core/rake_task'
require 'rubocop/rake_task'
require 'open3'

RSpec::Core::RakeTask.new(:spec)
RuboCop::RakeTask.new

task default: %i[rubocop spec]

desc 'Fail unless every public object has YARD docs, and list the ones that do not'
task :yard do
  output, status = Open3.capture2e('yard', 'stats', '--list-undoc')
  puts output
  abort 'yard stats failed' unless status.success?
  abort 'YARD documentation is below 100%' unless output.match?(/^\s*100\.00% documented$/)
end
