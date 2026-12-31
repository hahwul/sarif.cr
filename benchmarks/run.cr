require "../src/sarif"
require "digest/crc32"

# Measure the operation only. Keep the result live and verify it outside the loop.
private def measure(&)
  # A fixed amount of work lets external tools compare CPU time and peak RSS.
  if ARGV.includes?("--fixed")
    before = GC.stats.total_bytes
    start = Time.instant
    value = yield
    99.times { value = yield }
    elapsed = (Time.instant - start).total_nanoseconds
    allocated = GC.stats.total_bytes - before
    return {Digest::CRC32.checksum(value.to_s), elapsed / 100, allocated / 100}
  end

  value = yield
  count = 1
  loop do
    start = Time.instant
    count.times { value = yield }
    break if Time.instant - start >= 1.millisecond || count >= 65536
    count *= 2
  end

  times = [] of Float64
  allocations = [] of Float64
  5.times do
    before = GC.stats.total_bytes
    start = Time.instant
    count.times { value = yield }
    times << (Time.instant - start).total_nanoseconds / count
    allocations << (GC.stats.total_bytes - before) / count
  end
  {Digest::CRC32.checksum(value.to_s), times.sort![2], allocations.sort![2]}
end

private def run_case(op, fixture, size)
  if op.in?({"nested-id", "nested-level", "nested-count", "nested-errors", "nested-find"})
    return run_batch_case(op, fixture, size)
  end

  if op.in?({"match", "find", "direct", "reference", "severity"})
    return run_extended_case(op, fixture, size)
  end

  rules = Array.new(128) do |i|
    config = Sarif::ReportingConfiguration.new(level: i.even? ? Sarif::Level::Warning : Sarif::Level::Error)
    Sarif::ReportingDescriptor.new("R#{i}", default_configuration: config)
  end
  tool = Sarif::Tool.new(Sarif::ToolComponent.new("Example", rules: rules))
  results = Array.new(size) do |i|
    msg = Sarif::Message.new("Example")
    case fixture
    when "same"    then Sarif::Result.new(msg, "R127")
    when "cycle"   then Sarif::Result.new(msg, "R#{i % 128}")
    when "unknown" then Sarif::Result.new(msg, "unknown")
    when "indexed" then Sarif::Result.new(msg, rule_index: i % 128)
    when "mixed"   then Sarif::Result.new(msg, "R#{i % 8}", level: i % 3 == 0 ? Sarif::Level::Note : nil)
    else                raise "Unknown fixture"
    end
  end
  run = Sarif::Run.new(tool, results)
  case op
  when "counts"   then measure { run.result_counts_by_level }
  when "warnings" then measure { run.results_by_level(Sarif::Level::Warning).size }
  when "errors"   then measure { run.results_by_level(Sarif::Level::Error).size }
  when "filter"   then measure { run.find_results(level: Sarif::Level::Warning, kind: Sarif::ResultKind::Fail).size }
  when "resolve"  then measure { results.count { |r| r.resolve_rule(run) } }
  else                 raise "Unknown operation"
  end
end

private def run_extended_case(op, fixture, size)
  descriptors = Array.new(size) { |i| Sarif::ReportingDescriptor.new("group/r#{i}") }
  driver = Sarif::ToolComponent.new("Tool", rules: descriptors)
  run = Sarif::Run.new(Sarif::Tool.new(driver))
  id = case fixture
       when "child"   then "group/r#{size - 1}/child"
       when "absent"  then "unknown"
       when "deep"    then "group/r#{size - 1}/child/leaf"
       when "sibling" then "group/r#{size}/leaf"
       when "unicode" then "group/r#{size - 1}/결과"
       else                raise "Unknown rule reference"
       end
  result = Sarif::Result.new(Sarif::Message.new("Example"), rule_id: id)
  reference = Sarif::ReportingDescriptorReference.new(id: id)
  nested = Sarif::Result.new(Sarif::Message.new("Example"), rule: reference)
  case op
  when "match"     then measure { descriptors.count(&.matches_id?(id)) }
  when "find"      then measure { driver.find_rule(id).try(&.id) }
  when "direct"    then measure { result.resolve_rule(run).try(&.id) }
  when "reference" then measure { nested.resolve_rule(run).try(&.id) }
  when "severity"  then measure { result.effective_level(run) }
  else                  raise "Unknown operation"
  end
end

private def run_batch_case(op, fixture, size)
  rules = Array.new(48) do |i|
    config = Sarif::ReportingConfiguration.new(level: i.even? ? Sarif::Level::Warning : Sarif::Level::Error)
    Sarif::ReportingDescriptor.new("R#{i}", default_configuration: config)
  end
  tool = Sarif::Tool.new(Sarif::ToolComponent.new("Example", rules: rules))
  results = Array.new(size) do |i|
    index = 40 + i % 8
    msg = Sarif::Message.new("hit")
    id = "R#{index}"
    case fixture
    when "by-id"         then Sarif::Result.new(msg, rule: Sarif::ReportingDescriptorReference.new(id: id))
    when "by-index"      then Sarif::Result.new(msg, rule: Sarif::ReportingDescriptorReference.new(index: index))
    when "default-id"    then Sarif::Result.new(msg, rule_id: id, rule: Sarif::ReportingDescriptorReference.new)
    when "default-index" then Sarif::Result.new(msg, rule_index: index, rule: Sarif::ReportingDescriptorReference.new)
    when "unresolved"    then Sarif::Result.new(msg, rule: Sarif::ReportingDescriptorReference.new(id: "Other"))
    else                      raise "Unknown reference"
    end
  end
  run = Sarif::Run.new(tool, results)
  case op
  when "nested-id"     then measure { results.map { |r| r.resolve_rule(run).try(&.id) } }
  when "nested-level"  then measure { results.map { |r| r.effective_level(run) } }
  when "nested-count"  then measure { run.result_counts_by_level }
  when "nested-errors" then measure { run.results_by_level(Sarif::Level::Error).size }
  when "nested-find"   then measure { run.find_results(level: Sarif::Level::Warning).size }
  else                      raise "Unknown operation"
  end
end

# Read a subset or the entire case file on standard input.
STDIN.each_line do |line|
  next if line.empty? || line.starts_with?('#')
  fields = line.split('\t')
  crc, elapsed, allocated = run_case(fields[0], fields[1], fields[2].to_i)
  if expected = fields[3]?
    raise "Result changed for #{line} (got #{crc})" unless expected.to_u32 == crc
  end
  puts "#{fields[0]}\t#{fields[1]}\t#{fields[2]}\t#{crc}\t#{elapsed.round(2)}\t#{allocated.round(2)}"
  STDOUT.flush
end
