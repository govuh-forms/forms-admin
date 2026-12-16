require "rails_helper"

RSpec.describe "Forms authentication failure routing", type: :routing do
  it "retains the native failure endpoint outside GDS Signon without a conflicting named route" do
    skip "The built-in GDS Signon route is authoritative" if Settings.auth_provider == "gds_sso"

    expect(get: "/auth/failure").to route_to(controller: "authentication", action: "failure")
    expect(Rails.application.routes.named_routes.names).to include(:forms_auth_failure)
  end
end
