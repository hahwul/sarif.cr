require "../src/sarif"
require "digest/crc32"

# Measure the operation only. Keep the result live and verify it outside the loop.
private def measure(&)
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
