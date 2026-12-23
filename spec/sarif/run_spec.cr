require "../spec_helper"

describe Sarif::Run do
  it "round-trips null results and keeps omitted and empty results distinct" do
    ["null", "[]"].each do |value|
      json = %({"tool":{"driver":{"name":"T"}},"results":#{value}})
      JSON.parse(Sarif::Run.from_json(json).to_json)["results"].to_json.should eq(value)
    end
    run = Sarif::Run.from_json(%({"tool":{"driver":{"name":"T"}}}))
    JSON.parse(run.to_json)["results"]?.should be_nil
  end

  it "resolves index-only artifact URIs through nested URI base IDs" do
    log = Sarif.parse!(<<-JSON)
      {"version":"2.1.0","runs":[{"tool":{"driver":{"name":"T"}},"originalUriBaseIds":{
        "ROOT":{"uri":"file:///repo/"},"SOURCE":{"uri":"src/","uriBaseId":"ROOT"}},
        "artifacts":[{"location":{"uri":"main%20file.cr","uriBaseId":"SOURCE"}}],
        "results":[{"message":{"text":"m"},"locations":[{"physicalLocation":{"artifactLocation":{"index":0}}}]}]}]}
      JSON
    run = log.runs!.first
    uri = "file:///repo/src/main%20file.cr"
    run.resolve_artifact_uri(Sarif::ArtifactLocation.new(index: 0)).should eq(uri)
    log.find_locations_in_file(uri).size.should eq(1)
    log.find_locations_in_file("main%20file.cr").size.should eq(1)
    run.resolve_artifact_uri(Sarif::ArtifactLocation.new(index: -1)).should be_nil
    run.resolve_artifact_uri(Sarif::ArtifactLocation.new(uri: "x", uri_base_id: "MISSING")).should be_nil
    run.resolve_artifact_uri(Sarif::ArtifactLocation.new(uri: "%2e./outside.cr", uri_base_id: "SOURCE")).should be_nil
    run.original_uri_base_ids.not_nil!["ROOT"] = Sarif::ArtifactLocation.new(uri: "root/", uri_base_id: "SOURCE")
    run.resolve_artifact_uri(Sarif::ArtifactLocation.new(index: 0)).should be_nil
  end
  it "recognizes only complete parent segments in artifact paths" do
    run = Sarif::Run.from_json(%({"tool":{"driver":{"name":"T"}}}))
    %w[.. .%2E/x a/%2e%2E a/%2E./b].each do |path|
      run.resolve_artifact_uri(Sarif::ArtifactLocation.new(uri: path)).should be_nil
    end
    %w[... ..file a/file%2e. file?q=/../].each do |path|
      run.resolve_artifact_uri(Sarif::ArtifactLocation.new(uri: path)).should eq(path)
    end
  end

  it "treats an oversized port in an artifact URI as unresolved" do
    run = Sarif::Run.from_json(%({"tool":{"driver":{"name":"T"}}}))
    location = Sarif::ArtifactLocation.new(uri: "https://example.invalid:9999999999/src.cr")
    run.resolve_artifact_uri(location).should be_nil
  end

  it "returns nil for malformed UTF-8 in an artifact URI" do
    run = Sarif::Run.from_json(%({"tool":{"driver":{"name":"T"}}}))
    location = Sarif::ArtifactLocation.new(uri: "file:///src/" + String.new(Bytes[0xff]))
    run.resolve_artifact_uri(location).should be_nil
  end

  it "creates with tool" do
    run = Sarif::Run.new(
      tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "TestTool"))
    )
    run.tool.driver.name.should eq("TestTool")
    run.results.should be_nil
  end

  it "serializes with results" do
    run = Sarif::Run.new(
      tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Linter", version: "1.0")),
      results: [
        Sarif::Result.new(message: Sarif::Message.new(text: "Issue found"), rule_id: "R1"),
      ]
    )
    json = run.to_json
    parsed = JSON.parse(json)
    parsed["tool"]["driver"]["name"].as_s.should eq("Linter")
    parsed["results"][0]["message"]["text"].as_s.should eq("Issue found")
    parsed["results"][0]["ruleId"].as_s.should eq("R1")
  end

  it "supports invocations" do
    run = Sarif::Run.new(
      tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
      invocations: [
        Sarif::Invocation.new(execution_successful: true, command_line: "tool --check ."),
      ]
    )
    json = run.to_json
    parsed = JSON.parse(json)
    parsed["invocations"][0]["executionSuccessful"].as_bool.should be_true
    parsed["invocations"][0]["commandLine"].as_s.should eq("tool --check .")
  end

  it "supports artifacts" do
    run = Sarif::Run.new(
      tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
      artifacts: [
        Sarif::Artifact.new(
          location: Sarif::ArtifactLocation.new(uri: "src/main.cr"),
          mime_type: "text/x-crystal",
          roles: [Sarif::ArtifactRole::AnalysisTarget]
        ),
      ]
    )
    json = run.to_json
    parsed = JSON.parse(json)
    parsed["artifacts"][0]["location"]["uri"].as_s.should eq("src/main.cr")
    parsed["artifacts"][0]["mimeType"].as_s.should eq("text/x-crystal")
    parsed["artifacts"][0]["roles"][0].as_s.should eq("analysisTarget")
  end

  it "supports columnKind" do
    run = Sarif::Run.new(
      tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
      column_kind: Sarif::ColumnKind::Utf16CodeUnits
    )
    json = run.to_json
    parsed = JSON.parse(json)
    parsed["columnKind"].as_s.should eq("utf16CodeUnits")
  end

  it "supports versionControlProvenance" do
    run = Sarif::Run.new(
      tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
      version_control_provenance: [
        Sarif::VersionControlDetails.new(
          repository_uri: "https://github.com/example/repo",
          revision_id: "abc123",
          branch: "main"
        ),
      ]
    )
    json = run.to_json
    parsed = JSON.parse(json)
    parsed["versionControlProvenance"][0]["repositoryUri"].as_s.should eq("https://github.com/example/repo")
    parsed["versionControlProvenance"][0]["revisionId"].as_s.should eq("abc123")
    parsed["versionControlProvenance"][0]["branch"].as_s.should eq("main")
  end

  it "returns empty results from helpers when results is nil" do
    run = Sarif::Run.new(
      tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool"))
    )
    run.results_by_rule_id("R1").should be_empty
    run.results_by_level(Sarif::Level::Error).should be_empty
  end

  it "finds results by rule_id" do
    run = Sarif::Run.new(
      tool: Sarif::Tool.new(
        driver: Sarif::ToolComponent.new(name: "Tool",
          rules: [
            Sarif::ReportingDescriptor.new(id: "R1"),
            Sarif::ReportingDescriptor.new(id: "R2"),
          ]
        )
      ),
      results: [
        Sarif::Result.new(message: Sarif::Message.new(text: "A"), rule_id: "R1"),
        Sarif::Result.new(message: Sarif::Message.new(text: "B"), rule_id: "R2"),
        Sarif::Result.new(message: Sarif::Message.new(text: "C"), rule_id: "R1"),
      ]
    )
    run.results_by_rule_id("R1").size.should eq(2)
    run.results_by_rule_id("R2").size.should eq(1)
  end

  it "finds results by level" do
    run = Sarif::Run.new(
      tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
      results: [
        Sarif::Result.new(message: Sarif::Message.new(text: "A"), level: Sarif::Level::Error),
        Sarif::Result.new(message: Sarif::Message.new(text: "B"), level: Sarif::Level::Warning),
      ]
    )
    run.results_by_level(Sarif::Level::Error).size.should eq(1)
    run.results_by_level(Sarif::Level::Warning).size.should eq(1)
  end

  it "finds rule by id" do
    run = Sarif::Run.new(
      tool: Sarif::Tool.new(
        driver: Sarif::ToolComponent.new(name: "Tool",
          rules: [
            Sarif::ReportingDescriptor.new(id: "R1", name: "Rule1"),
            Sarif::ReportingDescriptor.new(id: "R2", name: "Rule2"),
          ]
        )
      )
    )
    run.rule_by_id("R1").not_nil!.name.should eq("Rule1")
    run.rule_by_id("R2").not_nil!.name.should eq("Rule2")
    run.rule_by_id("R999").should be_nil
  end

  it "round-trips through JSON" do
    run = Sarif::Run.new(
      tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "MyTool", version: "1.0")),
      results: [
        Sarif::Result.new(message: Sarif::Message.new(text: "Test"), level: Sarif::Level::Error),
      ],
      language: "en-US",
      column_kind: Sarif::ColumnKind::UnicodeCodePoints
    )
    restored = Sarif::Run.from_json(run.to_json)
    restored.tool.driver.name.should eq("MyTool")
    restored.results.not_nil!.size.should eq(1)
    restored.language.should eq("en-US")
    restored.column_kind.should eq(Sarif::ColumnKind::UnicodeCodePoints)
  end

  describe "#find_results" do
    it "filters by multiple criteria" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
        results: [
          Sarif::Result.new(message: Sarif::Message.new(text: "A"), rule_id: "R1", level: Sarif::Level::Error),
          Sarif::Result.new(message: Sarif::Message.new(text: "B"), rule_id: "R1", level: Sarif::Level::Warning),
          Sarif::Result.new(message: Sarif::Message.new(text: "C"), rule_id: "R2", level: Sarif::Level::Error),
        ]
      )
      run.find_results(rule_id: "R1", level: Sarif::Level::Error).size.should eq(1)
      run.find_results(rule_id: "R1").size.should eq(2)
      run.find_results(level: Sarif::Level::Error).size.should eq(2)
      run.find_results.size.should eq(3)
    end

    it "filters by kind" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
        results: [
          Sarif::Result.new(message: Sarif::Message.new(text: "A"), kind: Sarif::ResultKind::Pass),
          Sarif::Result.new(message: Sarif::Message.new(text: "B"), kind: Sarif::ResultKind::Fail),
        ]
      )
      run.find_results(kind: Sarif::ResultKind::Pass).size.should eq(1)
    end

    it "returns empty when results is nil" do
      run = Sarif::Run.new(tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")))
      run.find_results(rule_id: "R1").should be_empty
    end
  end

  describe "#result_counts_by_level" do
    it "counts results by level" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
        results: [
          Sarif::Result.new(message: Sarif::Message.new(text: "A"), level: Sarif::Level::Error),
          Sarif::Result.new(message: Sarif::Message.new(text: "B"), level: Sarif::Level::Warning),
          Sarif::Result.new(message: Sarif::Message.new(text: "C"), level: Sarif::Level::Error),
        ]
      )
      counts = run.result_counts_by_level
      counts[Sarif::Level::Error].should eq(2)
      counts[Sarif::Level::Warning].should eq(1)
    end
  end

  describe "#result_counts_by_rule_id" do
    it "counts results by rule_id" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
        results: [
          Sarif::Result.new(message: Sarif::Message.new(text: "A"), rule_id: "R1"),
          Sarif::Result.new(message: Sarif::Message.new(text: "B"), rule_id: "R2"),
          Sarif::Result.new(message: Sarif::Message.new(text: "C"), rule_id: "R1"),
        ]
      )
      counts = run.result_counts_by_rule_id
      counts["R1"].should eq(2)
      counts["R2"].should eq(1)
    end
  end

  describe "#valid?" do
    it "returns true for valid run" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
        results: [Sarif::Result.new(message: Sarif::Message.new(text: "issue"))]
      )
      run.valid?.should be_true
    end

    it "returns false when tool driver name is empty" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: ""))
      )
      run.valid?.should be_false
    end

    it "returns false when a result is invalid" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
        results: [Sarif::Result.new(message: Sarif::Message.new)]
      )
      run.valid?.should be_false
    end

    it "returns true when results is nil" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool"))
      )
      run.valid?.should be_true
    end
  end

  describe "#tool_component_for (SARIF 2.1.0 §3.54.2)" do
    it "returns the driver for a nil reference" do
      run = Sarif::Run.new(tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Driver")))
      run.tool_component_for(nil).not_nil!.name.should eq("Driver")
    end

    it "returns the driver for a reference with neither index nor guid" do
      run = Sarif::Run.new(tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Driver")))
      run.tool_component_for(Sarif::ToolComponentReference.new(name: "Driver")).not_nil!.name.should eq("Driver")
    end

    it "selects an extension by index" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(
          driver: Sarif::ToolComponent.new(name: "Driver"),
          extensions: [Sarif::ToolComponent.new(name: "Plugin")]
        )
      )
      run.tool_component_for(Sarif::ToolComponentReference.new(index: 0)).not_nil!.name.should eq("Plugin")
    end

    it "returns nil for an out-of-range extension index" do
      run = Sarif::Run.new(tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Driver")))
      run.tool_component_for(Sarif::ToolComponentReference.new(index: 3)).should be_nil
    end

    it "selects a component by guid regardless of hex letter case" do
      guid = "a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d"
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(
          driver: Sarif::ToolComponent.new(name: "Driver"),
          extensions: [Sarif::ToolComponent.new(name: "Plugin", guid: guid)]
        )
      )
      run.tool_component_for(Sarif::ToolComponentReference.new(guid: guid.upcase)).not_nil!.name.should eq("Plugin")
    end
  end

  describe "#resolve_rule_reference (SARIF 2.1.0 §3.52.3)" do
    it "resolves by index within the referenced component" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(
          driver: Sarif::ToolComponent.new(name: "Driver"),
          extensions: [
            Sarif::ToolComponent.new(name: "Plugin", rules: [Sarif::ReportingDescriptor.new(id: "EXT001")]),
          ]
        )
      )
      reference = Sarif::ReportingDescriptorReference.new(
        index: 0, tool_component: Sarif::ToolComponentReference.new(index: 0)
      )
      run.resolve_rule_reference(reference).not_nil!.id.should eq("EXT001")
    end

    it "resolves by guid within the referenced component" do
      guid = "a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d"
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(
          driver: Sarif::ToolComponent.new(name: "Driver", rules: [
            Sarif::ReportingDescriptor.new(id: "R0"),
            Sarif::ReportingDescriptor.new(id: "R1", guid: guid),
          ])
        )
      )
      run.resolve_rule_reference(Sarif::ReportingDescriptorReference.new(guid: guid.upcase)).not_nil!.id.should eq("R1")
    end

    # §3.52.4 NOTE: id "does not participate in the lookup"; §3.52.1: a
    # reference with only an id has no descriptor.
    it "does not look descriptors up by id" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(
          driver: Sarif::ToolComponent.new(name: "Driver", rules: [Sarif::ReportingDescriptor.new(id: "CA5350")])
        )
      )
      run.resolve_rule_reference(Sarif::ReportingDescriptorReference.new(id: "CA5350")).should be_nil
      run.resolve_rule_reference(Sarif::ReportingDescriptorReference.new(id: "CA5350/md5")).should be_nil
      run.resolve_rule_reference(Sarif::ReportingDescriptorReference.new(id: "CA5350", index: 3)).should be_nil
    end

    it "lets index win over a mismatching id" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(
          driver: Sarif::ToolComponent.new(name: "Driver", rules: [
            Sarif::ReportingDescriptor.new(id: "R0"),
            Sarif::ReportingDescriptor.new(id: "R1"),
          ])
        )
      )
      reference = Sarif::ReportingDescriptorReference.new(id: "R0", index: 1)
      run.resolve_rule_reference(reference).not_nil!.id.should eq("R1")
    end

    it "resolves notification references within notifications, not rules" do
      run = Sarif::Run.new(
        tool: Sarif::Tool.new(
          driver: Sarif::ToolComponent.new(
            name: "Driver",
            rules: [Sarif::ReportingDescriptor.new(id: "R0")],
            notifications: [Sarif::ReportingDescriptor.new(id: "N0")]
          )
        )
      )
      reference = Sarif::ReportingDescriptorReference.new(index: 0)
      run.resolve_notification_reference(reference).not_nil!.id.should eq("N0")
      run.resolve_rule_reference(reference).not_nil!.id.should eq("R0")
    end

    it "returns nil when the reference cannot be resolved" do
      run = Sarif::Run.new(tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Driver")))
      run.resolve_rule_reference(Sarif::ReportingDescriptorReference.new(id: "NOPE")).should be_nil
    end
  end
end
