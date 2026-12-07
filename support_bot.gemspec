# frozen_string_literal: true

require_relative "lib/support_bot/version"

Gem::Specification.new do |spec|
  spec.name = "support_bot"
  spec.version = SupportBot::VERSION
  spec.authors = ["Seth Horsley"]
  spec.summary = "Mountable support tickets engine with tenant and current_user support."
  spec.license = "MIT"
  spec.files = Dir["{app,config,db,lib}/**/*", "README.md"]
  spec.require_paths = ["lib"]

  spec.add_dependency "rails", ">= 7.2"
end
