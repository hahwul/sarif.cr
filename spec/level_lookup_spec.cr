require "./spec_helper"

describe Sarif::Run do
  it "resolves indexed and explicit levels separately and observes edits between queries" do
    error = Sarif::ReportingConfiguration.new(level: Sarif::Level::Error)
    rules = [Sarif::ReportingDescriptor.new("R", default_configuration: error), Sarif::ReportingDescriptor.new("S")]
    tool = Sarif::Tool.new(Sarif::ToolComponent.new("Driver", rules: rules))
    msg = Sarif::Message.new("text")
    plain = Sarif::Result.new(msg, "R")
    indexed = Sarif::Result.new(msg, "R", rule_index: 1)
    explicit = Sarif::Result.new(msg, "R", level: Sarif::Level::Note)
    run = Sarif::Run.new(tool, [plain, indexed, explicit, plain])
    run.result_counts_by_level[Sarif::Level::Error].should eq(2)
    run.results_by_level(Sarif::Level::Warning).should eq([indexed])
    error.level = Sarif::Level::Note
    run.find_results(level: Sarif::Level::Note).should eq([plain, explicit, plain])
    run.results = Array.new(32, plain)
    run.result_counts_by_level[Sarif::Level::Note].should eq(32)
    error.level = Sarif::Level::Error
    run.results_by_level(Sarif::Level::Note).should be_empty
    indexed.rule_index = 99
    indexed.resolve_rule(run).should be(rules.first)
  end
end
