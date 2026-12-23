require "json"

module Sarif
  # The SARIF version supported by this library.
  SARIF_VERSION = "2.1.0"

  # The default JSON schema URI for SARIF 2.1.0.
  SARIF_SCHEMA = "https://docs.oasis-open.org/sarif/sarif/v2.1.0/errata01/os/schemas/sarif-schema-2.1.0.json"

  # The root object of a SARIF log file.
  #
  # A `SarifLog` contains zero or more `Run` objects (or `null` runs when the tool failed to start), each representing
  # a single invocation of a static analysis tool.
  #
  # ```
  # log = Sarif::SarifLog.new(runs: [
  #   Sarif::Run.new(tool: Sarif::Tool.new(
  #     driver: Sarif::ToolComponent.new(name: "MyTool")
  #   )),
  # ])
  # puts log.to_pretty_json
  # ```
  #
  # See: [SARIF 2.1.0 §3.13](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html#_Toc34317483)
  class SarifLog
    include JSON::Serializable

    property version : String

    @[JSON::Field(key: "$schema")]
    property schema : String? = nil

    # `null` when the tool failed to start or could not construct a run
    # (§3.13.4); `[]` when it ran but no runs were performed. The key is
    # always emitted, as `"runs": null` when nil. Use `#runs!` when a `null`
    # runs array is not acceptable to the caller.
    @[JSON::Field(emit_null: true, presence: true)]
    property runs : Array(Run)?

    @[JSON::Field(ignore: true)]
    @runs_present = false

    @[JSON::Field(key: "inlineExternalProperties")]
    property inline_external_properties : Array(ExternalProperties)? = nil

    @[JSON::Field(key: "properties")]
    property properties : PropertyBag? = nil

    def initialize(@runs : Array(Run)?, @version : String = SARIF_VERSION,
                   @schema : String? = SARIF_SCHEMA,
                   @inline_external_properties : Array(ExternalProperties)? = nil,
                   @properties : PropertyBag? = nil)
    end

    # `runs` is nilable but still required (§3.13.4): reject a missing key
    # while accepting an explicit `null`.
    def self.new(pull : JSON::PullParser)
      line, column = pull.location
      log = previous_def
      unless log.@runs_present
        raise JSON::SerializableError.new("Missing JSON attribute: runs", to_s, "runs", line, column, nil)
      end
      log
    end

    # Like `Object.from_json`, but ignores a leading UTF-8 byte order mark
    # (RFC 8259 §8.1). Output never contains one.
    def self.from_json(string_or_io : String | IO) : self
      new JSON::PullParser.new(skip_bom(string_or_io))
    end

    private BOM = "\uFEFF"

    private def self.skip_bom(json : String) : String | IO
      return json unless json.starts_with?(BOM)
      IO::Memory.new(json).tap(&.skip(BOM.bytesize)) # read-only view, no copy
    end

    private def self.skip_bom(io : IO) : String | IO
      head = io.peek
      if head && head.size >= BOM.bytesize
        io.skip(BOM.bytesize) if head[0, BOM.bytesize] == BOM.to_slice
        io
      else
        # `peek` unsupported, or a short first read (pipe/socket): buffer it.
        skip_bom(io.gets_to_end)
      end
    end

    # Returns `runs`, raising `Sarif::Error` if it is `null` (the tool
    # failed to start, §3.13.4).
    def runs! : Array(Run)
      runs || raise Error.new("SarifLog runs is null (the tool failed to start)")
    end

    # Returns a log with its inline external properties applied to the runs
    # (SARIF 2.1.0 §3.13.5, §3.15). Raises `Error` if a reference cannot be resolved.
    def resolve_external_properties : SarifLog
      resolve_external_properties do |uri|
        raise Error.new("No external property file loader was supplied for '#{uri}'")
      end
    end

    # Also resolves separate files using the caller's loader. Pass the root
    # document's URI as `base_uri` to resolve relative file references (§3.16.3).
    # The source log and the loaded property objects are not modified.
    def resolve_external_properties(*, base_uri : String? = nil, &loader : String -> ExternalProperties) : SarifLog
      resolver = ExternalPropertyResolver.new(inline_external_properties, base_uri, loader)
      resolved = dup
      resolved.runs = runs.try &.map_with_index { |run, i| resolver.resolve(run, "$.runs[#{i}]") }
      resolved
    end

    # Returns all results from all runs, flattened into a single array.
    def all_results : Array(Result)
      return [] of Result unless runs = self.runs

      # Unfiltered results have a known total size. Copy each run in bulk
      # and keep the returned array independent of the run arrays.
      total = runs.sum { |run| run.results.try(&.size) || 0 }
      results = Array(Result).new(total)
      runs.each { |run| run.results.try { |items| results.concat(items) } }
      results
    end

    # Returns results matching the given severity level across all runs.
    # The effective level is resolved against each result's own run so that
    # rule `defaultConfiguration.level` inheritance is honored.
    def results_by_level(level : Level) : Array(Result)
      find_results(level: level)
    end

    # Returns results matching the given rule ID across all runs.
    def results_by_rule_id(rule_id : String) : Array(Result)
      find_results(rule_id: rule_id)
    end

    # Filters results by multiple criteria simultaneously.
    # All provided criteria must match (AND logic). Omitted criteria are ignored.
    def find_results(rule_id : String? = nil, level : Level? = nil,
                     kind : ResultKind? = nil) : Array(Result)
      return all_results unless rule_id || level || kind

      matched = [] of Result
      runs.try &.each do |run|
        run.results.try &.each do |r|
          next if rule_id && r.effective_rule_id != rule_id
          next if level && r.effective_level(run) != level
          next if kind && r.effective_kind != kind
          matched << r
        end
      end
      matched
    end

    # Returns all locations that reference the given file URI across all results.
    #
    # An `artifactLocation` without a `uri` names its file through `index` into
    # its run's `artifacts` (§3.4.2). An absolute URI can also match a
    # location through its run's `originalUriBaseIds` (§3.14.14).
    def find_locations_in_file(uri : String) : Array(Location)
      locations = [] of Location
      return locations unless uri.valid_encoding?
      absolute = Sarif.absolute_uri?(uri)
      runs.try &.each do |run|
        run.results.try &.each do |result|
          result.locations.try &.each do |loc|
            next unless artifact_loc = loc.physical_location.try(&.artifact_location)
            next unless target = location_target(run, artifact_loc)
            # Without a base ID, resolution can only return the original URI
            # or nil. Avoid parsing every unrelated URI for an absolute query.
            if target.uri == uri || (absolute && target.uri_base_id && run.resolve_artifact_uri(artifact_loc) == uri)
              locations << loc
            end
          end
        end
      end
      locations
    end

    private def location_target(run : Run, artifact_loc : ArtifactLocation) : ArtifactLocation?
      return artifact_loc if artifact_loc.uri
      if (idx = artifact_loc.index) && idx >= 0
        run.artifacts.try(&.[idx]?).try(&.location)
      end
    end

    # Returns a hash mapping each severity level to the count of results at that level.
    def result_counts_by_level : Hash(Level, Int32)
      counts = {} of Level => Int32
      runs.try &.each do |run|
        run.results.try &.each do |r|
          lvl = r.effective_level(run)
          counts[lvl] = (counts[lvl]? || 0) + 1
        end
      end
      counts
    end

    # Returns a hash mapping each rule ID to the count of results for that rule.
    def result_counts_by_rule_id : Hash(String, Int32)
      counts = {} of String => Int32
      runs.try &.each do |run|
        run.results.try &.each do |r|
          if rid = r.effective_rule_id
            counts[rid] = (counts[rid]? || 0) + 1
          end
        end
      end
      counts
    end

    # Returns true if the log passes basic structural validation.
    # For comprehensive validation, use `Validator#validate`.
    def valid? : Bool
      return false unless version == SARIF_VERSION
      runs.try &.each do |run|
        return false unless run.valid?
      end
      true
    end
  end
end
