require "./spec_helper"

describe Sarif::ToolComponent do
  it "uses the closest parent only after checking for an exact rule" do
    ids = ["", "규칙", "규칙/분류", "규칙/분류/검사", "tail/"]
    rules = ids.map { |id| Sarif::ReportingDescriptor.new(id) }
    driver = Sarif::ToolComponent.new("Demo", rules: rules)
    driver.find_rule("규칙/분류").should eq(rules[2])
    driver.find_rule("규칙/분류/검사/대상").should eq(rules[3])
    driver.find_rule("tail//part").should eq(rules[4])
    ["", "규칙/분류/", "규칙/분류/다른/검사", "/orphan", "규칙-다른", "tail//"].each do |key|
      expected = rules.find { |rule| rule.id == key } || rules.find(&.matches_id?(key))
      driver.find_rule(key).should eq(expected)
    end
    rules[1].matches_id?("규칙/분류").should be_true
    rules[1].matches_id?("규칙/분류/검사").should be_false
    rules[1].matches_id?("규칙/").should be_false
  end
end
