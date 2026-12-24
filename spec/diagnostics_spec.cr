require "./spec_helper"

describe "SARIF diagnostics" do
  it "hides invocation details and captured artifacts while preserving JSON" do
    inv = Sarif::Invocation.new(true, "private-cli", ["private-arg"], environment_variables: {"KEY" => "private-env"})
    inv.inspect.should contain("execution_successful: true")
    inv.to_json.should contain("private-env")
    {inv, Sarif::ArtifactContent.new("private-body"), Sarif::ArtifactContent.new(binary: "private-binary")}.each do |value|
      [value].inspect.should_not contain("private-")
      value.to_json.should contain("private-")
    end
  end
end

describe "SARIF HTTP diagnostics" do
  it "reports only numeric identifiers and status codes" do
    request = Sarif::WebRequest.new(index: 1, target: "private-url", headers: {"Cookie" => "private-cookie"})
    response = Sarif::WebResponse.new(status_code: 201, headers: {"Set-Cookie" => "private-cookie"})
    request.inspect.should contain("index: 1")
    response.inspect.should contain("status_code: 201")
    {request, response}.each do |message|
      [message].inspect.should_not contain("private-")
      message.to_json.should contain("private-cookie")
    end
  end
end
