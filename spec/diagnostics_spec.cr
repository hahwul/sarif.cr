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
