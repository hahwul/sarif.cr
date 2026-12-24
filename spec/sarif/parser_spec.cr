require "file_utils"
require "../spec_helper"

describe "Sarif.parse" do
  it "parses minimal SARIF JSON" do
    json = %({
      "version": "2.1.0",
      "$schema": "https://docs.oasis-open.org/sarif/sarif/v2.1.0/cos02/schemas/sarif-schema-2.1.0.json",
      "runs": [
        {
          "tool": {
            "driver": {
              "name": "TestTool"
            }
          }
        }
      ]
    })
    log = Sarif.parse(json)
    log.version.should eq("2.1.0")
    log.runs!.size.should eq(1)
    log.runs![0].tool.driver.name.should eq("TestTool")
  end

  it "parses SARIF with results" do
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "Linter" } },
        "results": [{
          "message": { "text": "Issue found" },
          "ruleId": "R001",
          "level": "error",
          "locations": [{
            "physicalLocation": {
              "artifactLocation": { "uri": "src/main.cr" },
              "region": { "startLine": 10, "startColumn": 5 }
            }
          }]
        }]
      }]
    })
    log = Sarif.parse(json)
    result = log.runs![0].results.not_nil![0]
    result.rule_id.should eq("R001")
    result.level.should eq(Sarif::Level::Error)
    result.locations.not_nil![0].physical_location.not_nil!
      .artifact_location.not_nil!.uri.should eq("src/main.cr")
    result.locations.not_nil![0].physical_location.not_nil!
      .region.not_nil!.start_line.should eq(10)
  end

  it "parses with camelCase field mapping" do
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "Tool", "informationUri": "https://example.com" } },
        "columnKind": "utf16CodeUnits",
        "defaultEncoding": "utf-8"
      }]
    })
    log = Sarif.parse(json)
    log.runs![0].tool.driver.information_uri.should eq("https://example.com")
    log.runs![0].column_kind.should eq(Sarif::ColumnKind::Utf16CodeUnits)
    log.runs![0].default_encoding.should eq("utf-8")
  end
end

describe "Sarif.parse with malformed JSON" do
  it "raises Sarif::Error on invalid JSON syntax" do
    expect_raises(Sarif::Error, /Failed to parse SARIF JSON/) do
      Sarif.parse("{ invalid json }")
    end
  end

  it "raises Sarif::Error on empty string" do
    expect_raises(Sarif::Error, /Failed to parse SARIF JSON/) do
      Sarif.parse("")
    end
  end

  it "raises Sarif::Error on missing required fields" do
    expect_raises(Sarif::Error, /Failed to parse SARIF JSON/) do
      Sarif.parse(%({ "version": "2.1.0" }))
    end
  end

  it "raises Sarif::Error on wrong JSON type for field" do
    expect_raises(Sarif::Error, /Failed to parse SARIF JSON/) do
      Sarif.parse(%({
        "version": "2.1.0",
        "runs": "not an array"
      }))
    end
  end
end

describe "Sarif.parse!" do
  it "succeeds for valid SARIF" do
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "ValidTool" } },
        "results": [{
          "message": { "text": "Valid issue" },
          "ruleId": "R1"
        }]
      }]
    })
    log = Sarif.parse!(json)
    log.runs![0].tool.driver.name.should eq("ValidTool")
  end

  it "raises for empty tool name" do
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "" } }
      }]
    })
    expect_raises(Sarif::ParseError, /validation failed/) do
      Sarif.parse!(json)
    end
  end

  it "provides access to validation errors via ParseError" do
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "" } }
      }]
    })
    begin
      Sarif.parse!(json)
      fail "Expected ParseError"
    rescue ex : Sarif::ParseError
      ex.validation_errors.should_not be_empty
      ex.validation_errors[0].path.should eq("$.runs[0].tool.driver.name")
    end
  end
end

describe "Sarif.parse with IO" do
  it "parses SARIF from IO" do
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "IOTool" } }
      }]
    })
    io = IO::Memory.new(json)
    log = Sarif.parse(io)
    log.runs![0].tool.driver.name.should eq("IOTool")
  end
end

describe "Sarif.from_file" do
  it "reads and parses a SARIF file" do
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "FileTool" } }
      }]
    })
    tmp = File.tempfile("sarif", ".json") do |f|
      f.print json
    end
    begin
      log = Sarif.from_file(tmp.path)
      log.runs![0].tool.driver.name.should eq("FileTool")
    ensure
      tmp.delete
    end
  end
end

class EndlessIO < IO
  getter bytes_read = 0_i64

  def read(slice : Bytes) : Int32
    slice.fill(' '.ord.to_u8)
    @bytes_read += slice.size
    slice.size
  end

  def write(slice : Bytes) : Nil
    raise IO::Error.new("read-only")
  end
end

describe "Sarif.parse with max_size" do
  it "accepts input within size limit" do
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "Tool" } }
      }]
    })
    log = Sarif.parse(json, max_size: 1024_i64)
    log.runs![0].tool.driver.name.should eq("Tool")
  end

  it "rejects input exceeding size limit" do
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "Tool" } }
      }]
    })
    expect_raises(Sarif::Error, /exceeds maximum allowed size/) do
      Sarif.parse(json, max_size: 10_i64)
    end
  end

  it "rejects IO input exceeding size limit" do
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "Tool" } }
      }]
    })
    io = IO::Memory.new(json)
    expect_raises(Sarif::Error, /exceeds maximum allowed size/) do
      Sarif.parse(io, max_size: 10_i64)
    end
  end

  it "stops reading an IO once it passes max_size" do
    # An endless producer: the cap must bound what is read, not just what is
    # parsed, or `max_size` cannot protect against a hostile stream.
    io = EndlessIO.new
    expect_raises(Sarif::Error, /exceeds maximum allowed size/) do
      Sarif.parse(io, max_size: 1024_i64)
    end
    io.bytes_read.should be <= 1024 + 8192
  end

  it "rejects an out-of-range IO cap as Sarif::Error like the String overload" do
    json = %({"version": "2.1.0", "runs": []})
    Sarif.parse(IO::Memory.new(json), max_size: Int64::MAX).runs!.should be_empty
    expect_raises(Sarif::Error, /exceeds maximum allowed size/) do
      Sarif.parse(IO::Memory.new(json), max_size: -5_i64)
    end
  end

  it "caps a non-regular file (FIFO) by bytes read, not by File.size" do
    dir = File.tempname("sarif-fifo")
    Dir.mkdir(dir)
    fifo = File.join(dir, "in.sarif")
    Process.run("mkfifo", [fifo]).success?.should be_true
    # A separate writer process, so a blocking FIFO open cannot deadlock this
    # thread. It gets SIGPIPE once the reader stops at the cap.
    script = %(printf '{"version": "2.1.0", "runs": []'; head -c 4096 /dev/zero | tr '\\0' ' '; printf '}')
    writer = Process.new("sh", ["-c", "(#{script}) > #{Process.quote(fifo)}"])
    begin
      expect_raises(Sarif::Error, /exceeds maximum allowed size/) do
        Sarif.from_file(fifo, max_size: 100_i64)
      end
    ensure
      writer.wait
      FileUtils.rm_rf(dir)
    end
  end

  it "rejects file exceeding size limit" do
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "Tool" } }
      }]
    })
    tmp = File.tempfile("sarif", ".json") do |f|
      f.print json
    end
    begin
      expect_raises(Sarif::Error, /exceeds maximum allowed size/) do
        Sarif.from_file(tmp.path, max_size: 10_i64)
      end
    ensure
      tmp.delete
    end
  end

  it "exposes a documented DEFAULT_MAX_SIZE for callers parsing untrusted input" do
    Sarif::DEFAULT_MAX_SIZE.should be > 0
    json = %({
      "version": "2.1.0",
      "runs": [{
        "tool": { "driver": { "name": "Tool" } }
      }]
    })
    # The constant is meant to be opt-in: a caller passing it should still
    # be able to parse legitimate SARIF that's well under the cap.
    log = Sarif.parse(json, max_size: Sarif::DEFAULT_MAX_SIZE)
    log.runs![0].tool.driver.name.should eq("Tool")
  end
end

describe "Sarif.from_file with file errors" do
  it "raises Sarif::Error for non-existent file" do
    expect_raises(Sarif::Error, /File not found/) do
      Sarif.from_file("/tmp/nonexistent_sarif_file_#{Random.rand(100000)}.json")
    end
  end

  it "raises Sarif::Error for invalid JSON in file" do
    tmp = File.tempfile("sarif", ".json") do |f|
      f.print "{ invalid json }"
    end
    begin
      expect_raises(Sarif::Error, /Failed to parse SARIF file/) do
        Sarif.from_file(tmp.path)
      end
    ensure
      tmp.delete
    end
  end

  it "raises Sarif::Error (not a bare IO::Error) when path is a directory" do
    dir = File.tempname("sarif_dir")
    Dir.mkdir(dir)
    begin
      expect_raises(Sarif::Error, /Failed to read SARIF file/) do
        Sarif.from_file(dir)
      end
    ensure
      Dir.delete(dir)
    end
  end
end

describe "Sarif::Validator with array limits" do
  it "detects runs array exceeding max_runs" do
    log = Sarif::SarifLog.new(
      runs: [
        Sarif::Run.new(tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool1"))),
        Sarif::Run.new(tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool2"))),
        Sarif::Run.new(tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool3"))),
      ]
    )
    result = Sarif::Validator.new(max_runs: 2).validate(log)
    result.valid?.should be_false
    result.errors.any? { |e| e.message.try(&.includes?("exceeds maximum")) }.should be_true
  end

  it "detects results array exceeding max_results" do
    log = Sarif::SarifLog.new(
      runs: [
        Sarif::Run.new(
          tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
          results: [
            Sarif::Result.new(message: Sarif::Message.new(text: "A")),
            Sarif::Result.new(message: Sarif::Message.new(text: "B")),
            Sarif::Result.new(message: Sarif::Message.new(text: "C")),
          ]
        ),
      ]
    )
    result = Sarif::Validator.new(max_results: 2).validate(log)
    result.valid?.should be_false
    result.errors.any? { |e| e.message.try(&.includes?("exceeds maximum")) }.should be_true
  end

  it "passes when within limits" do
    log = Sarif::SarifLog.new(
      runs: [
        Sarif::Run.new(
          tool: Sarif::Tool.new(driver: Sarif::ToolComponent.new(name: "Tool")),
          results: [Sarif::Result.new(message: Sarif::Message.new(text: "A"))]
        ),
      ]
    )
    result = Sarif::Validator.new(max_runs: 5, max_results: 10).validate(log)
    result.valid?.should be_true
  end
end

describe "Sarif.parse with null runs (§3.13.4)" do
  null_runs = %({"version": "2.1.0", "runs": null})

  it "accepts runs: null and round-trips it as an explicit null" do
    log = Sarif.parse(null_runs)
    log.runs.should be_nil
    log.all_results.should be_empty
    log.result_counts_by_level.should be_empty
    log.valid?.should be_true
    Sarif::Validator.new(max_runs: 1).validate(log).valid?.should be_true
    JSON.parse(log.to_json).as_h["runs"].raw.should be_nil
    Sarif.parse!(log.to_json).runs.should be_nil
  end

  it "always emits the schema-required runs key for a programmatic nil" do
    JSON.parse(Sarif::SarifLog.new(runs: nil).to_json).as_h.has_key?("runs").should be_true
  end

  it "still rejects a missing runs key" do
    expect_raises(Sarif::Error, /Missing JSON attribute: runs.*at line 1, column 1/m) do
      Sarif.parse(%({"version": "2.1.0"}))
    end
  end

  it "runs! raises Sarif::Error on null and returns the array otherwise" do
    expect_raises(Sarif::Error, /null/) { Sarif.parse(null_runs).runs! }
    Sarif.parse(%({"version": "2.1.0", "runs": []})).runs!.should be_empty
  end
end

describe "Sarif.parse with a UTF-8 BOM (RFC 8259 §8.1)" do
  json = "\uFEFF" + %({"version": "2.1.0", "runs": []})

  it "ignores a leading BOM in a String" do
    Sarif.parse(json).runs!.should be_empty
  end

  it "ignores a leading BOM in an IO, streamed or size-capped" do
    Sarif.parse(IO::Memory.new(json)).runs!.should be_empty
    Sarif.parse(IO::Memory.new(json), max_size: 1024_i64).runs!.should be_empty
  end

  it "ignores a leading BOM in SarifLog.from_json" do
    Sarif::SarifLog.from_json(json).runs!.should be_empty
  end

  it "ignores a BOM split across short reads (pipe)" do
    reader, writer = IO.pipe
    spawn do
      writer.write(json.to_slice[0, 1])
      writer.flush
      Fiber.yield
      writer.write(json.to_slice[1..])
      writer.close
    end
    Sarif.parse(reader).runs!.should be_empty
  end

  it "ignores a leading BOM in a file" do
    path = File.tempname("bom", ".sarif")
    File.write(path, json)
    begin
      Sarif.from_file(path).runs!.should be_empty
    ensure
      File.delete(path)
    end
  end

  it "never emits a BOM" do
    Sarif.parse(json).to_json.starts_with?('{').should be_true
  end

  it "still rejects a BOM that is not leading" do
    expect_raises(Sarif::Error) { Sarif.parse(%( \uFEFF{"version": "2.1.0", "runs": []})) }
  end
end

describe "SARIF byte limit boundaries" do
  it "accepts an exact file budget including the UTF-8 BOM" do
    json = "\u{FEFF}" + %({"version":"2.1.0","runs":[]})
    tmp = File.tempfile("sarif", ".json") { |io| io << json }
    begin
      Sarif.from_file(tmp.path, max_size: json.bytesize.to_i64).runs!.should be_empty
      Sarif.from_file(tmp.path, max_size: Int64::MAX).runs!.should be_empty
      expect_raises(Sarif::Error, /exceeds maximum allowed size/) do
        Sarif.from_file(tmp.path, max_size: json.bytesize.to_i64 - 1)
      end
    ensure
      tmp.delete
    end
  end

  it "does not advance a stream when the configured size is negative" do
    io = IO::Memory.new("{}")
    expect_raises(Sarif::Error, /exceeds maximum allowed size/) { Sarif.parse(io, max_size: -1_i64) }
    io.pos.should eq(0)
  end
end

describe "Malformed SARIF encoding" do
  it "reports a domain error across string, stream, and file inputs" do
    raw = %({"version":"2.1.\xff","runs":[]})
    expect_raises(Sarif::Error, /Failed to parse/) { Sarif.parse(raw) }
    {nil, raw.bytesize.to_i64}.each do |limit|
      io = IO::Memory.new(raw)
      expect_raises(Sarif::Error, /Failed to parse/) { Sarif.parse(io, max_size: limit) }
      io.closed?.should be_false
    end
    file = File.tempfile("report") { |io| io << raw }
    begin
      expect_raises(Sarif::Error, /Failed to parse/) { Sarif.from_file(file.path) }
    ensure
      file.delete
    end
  end
end

describe "SARIF error context" do
  it "retains causes for decoder failures and missing files" do
    {"{", IO::Memory.new("{")}.each do |input|
      error = expect_raises(Sarif::Error) { Sarif.parse(input) }
      error.cause.should be_a(JSON::ParseException)
    end
    error = expect_raises(Sarif::Error) { Sarif.from_file(File.tempname("missing-sarif")) }
    error.cause.should be_a(File::NotFoundError)
  end
end
