# Lets host layouts render inside the engine: route helpers the engine doesn't define
# (root_path, courses_path, ...) fall through to the host app's routes.
module SupportBot::MainAppRoutesHelper
  def method_missing(name, ...)
    main_app_route?(name) ? main_app.public_send(name, ...) : super
  end

  def respond_to_missing?(name, include_private = false)
    main_app_route?(name) || super
  end

  private

  def main_app_route?(name)
    name.end_with?("_path", "_url") && main_app.respond_to?(name)
  end
end
