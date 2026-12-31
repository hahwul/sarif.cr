require "./spec_helper"

describe Sarif::Result do
  it "applies per-result defaults without changing a shared rule reference" do
    rules = [Sarif::ReportingDescriptor.new("one"), Sarif::ReportingDescriptor.new("two")]
    run = Sarif::Run.new(Sarif::Tool.new(Sarif::ToolComponent.new("demo", rules: rules)))
    ref = Sarif::ReportingDescriptorReference.new
    msg = Sarif::Message.new("Text")
    a = Sarif::Result.new(msg, rule_id: "one", rule: ref)
    b = Sarif::Result.new(msg, rule_index: 1, rule: ref)
    a.resolve_rule(run).should eq(rules[0])
    b.resolve_rule(run).should eq(rules[1])
    ref.id.should be_nil
    ref.index.should be_nil
    ref.index = -1
    b.resolve_rule(run).should be_nil
    ref.id = "two"
    a.resolve_rule(run).should eq(rules[1])
  end

  it "keeps explicit nested IDs and indexed references distinct during aggregation" do
    err = Sarif::ReportingConfiguration.new(level: Sarif::Level::Error)
    rules = [Sarif::ReportingDescriptor.new("a"), Sarif::ReportingDescriptor.new("b", default_configuration: err)]
    results = Array.new(32) do |i|
      ref = Sarif::ReportingDescriptorReference.new(id: "b", index: i.even? ? 0 : nil)
      Sarif::Result.new(Sarif::Message.new("hit"), rule_id: "a", rule: ref)
    end
    run = Sarif::Run.new(Sarif::Tool.new(Sarif::ToolComponent.new("demo", rules: rules)), results)
    run.results_by_level(Sarif::Level::Error).size.should eq(16)
    run.results_by_level(Sarif::Level::Warning).size.should eq(16)
  end
end
