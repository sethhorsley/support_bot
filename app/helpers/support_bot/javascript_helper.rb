# Loads the host app's JavaScript in the engine's default layout, so the rich text editor
# (Trix, Lexxy, ...) starts whether the host uses importmap-rails or a bundler (jsbundling).
module SupportBot::JavascriptHelper
  # @return [ActiveSupport::SafeBuffer] the host's importmap tags when it has pins,
  #   otherwise its bundled application.js
  def support_bot_javascript_tags
    if respond_to?(:javascript_importmap_tags) && Rails.application.importmap.packages.any?
      javascript_importmap_tags
    else
      javascript_include_tag "application", "data-turbo-track": "reload", type: "module"
    end
  end
end
