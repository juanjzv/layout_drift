# frozen_string_literal: true

require_relative 'lib/layout_drift/version'

Gem::Specification.new do |spec|
  spec.name = 'layout_drift'
  spec.version = LayoutDrift::VERSION
  spec.authors = ['Juan Zenón']
  spec.summary = "Detects when a page's layout changes and shows which CSS or XPath selectors broke."
  spec.homepage = 'https://github.com/juanjzv/layout_drift'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.2'
  spec.metadata['rubygems_mfa_required'] = 'true'
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, &:read).split("\x0").reject do |file|
    file == File.basename(__FILE__) ||
      file.start_with?(*%w[spec/ test/ features/ .git .github Gemfile bin/ pages/ eval/ script/])
  end
  spec.bindir = 'exe'
  spec.executables = ['layout_drift']
  spec.require_paths = ['lib']
  spec.add_dependency 'mongoid', '~> 9.0'
  spec.add_dependency 'nokogiri', '~> 1.16'
  spec.add_dependency 'nokolexbor', '~> 0.8.0'
  spec.add_development_dependency 'rake'
  spec.add_development_dependency 'rspec'
  spec.add_development_dependency 'rubocop'
  spec.add_development_dependency 'rubocop-rspec'
  spec.add_development_dependency 'webmock'
  spec.add_development_dependency 'yard', '~> 0.9'
end
