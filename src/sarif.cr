require "json"
require "uri"

module Sarif
  VERSION = "0.2.0"

  # A GUID-valued string (SARIF 2.1.0 §3.5.3): an RFC 4122 UUID, whose third
  # group starts with the version (1-5) and fourth group with the variant
  # (8, 9, a or b). Same pattern as the official sarif-schema-2.1.0.json.
  GUID_PATTERN = /\A[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}\z/

  # Returns whether a string is a well-formed SARIF GUID.
  def self.valid_guid?(value : String) : Bool
    value.valid_encoding? && GUID_PATTERN.matches?(value)
  end

  # Checks for an absolute URI scheme without matching invalid UTF-8.
  def self.absolute_uri?(value : String) : Bool
    value.valid_encoding? && value.matches?(/\A[a-zA-Z][a-zA-Z0-9+\-.]*:/)
  end

  # Match an entire parent segment, including mixed literal and encoded
  # dots (RFC 3986 §2.3). Callers check UTF-8 before matching.
  PARENT_SEGMENT = /(?:\A|\/)(?:\.|%2[eE]){2}(?:\/|\z)/

  # Whether `rank` is a value `result.rank` (§3.27.25) or
  # `reportingConfiguration.rank` (§3.50.4) may hold: 0.0 to 100.0 inclusive,
  # or -1.0, the "unknown" default that the schema (minimum -1.0) also allows
  # explicitly.
  def self.valid_rank?(rank : Float64) : Bool
    rank == -1.0 || (0.0..100.0).includes?(rank)
  end
end

# Errors and foundation
require "./sarif/errors"

# Enums and foundation
require "./sarif/enums"
require "./sarif/property_bag"
require "./sarif/multiformat_message_string"
require "./sarif/message"
require "./sarif/artifact_content"
require "./sarif/artifact_location"
require "./sarif/address"
require "./sarif/rectangle"
require "./sarif/region"
require "./sarif/physical_location"
require "./sarif/logical_location"
require "./sarif/location_relationship"
require "./sarif/location"

# Reporting descriptors and tool
require "./sarif/tool_component_reference"
require "./sarif/reporting_descriptor_reference"
require "./sarif/reporting_descriptor_relationship"
require "./sarif/reporting_configuration"
require "./sarif/reporting_descriptor"
require "./sarif/configuration_override"
require "./sarif/translation_metadata"
require "./sarif/tool_component"
require "./sarif/tool"

# Result supporting types
require "./sarif/suppression"
require "./sarif/result_provenance"
require "./sarif/stack_frame"
require "./sarif/stack"
require "./sarif/web_request"
require "./sarif/web_response"
require "./sarif/thread_flow_location"
require "./sarif/thread_flow"
require "./sarif/code_flow"
require "./sarif/node"
require "./sarif/edge"
require "./sarif/graph"
require "./sarif/edge_traversal"
require "./sarif/graph_traversal"
require "./sarif/replacement"
require "./sarif/artifact_change"
require "./sarif/fix"
require "./sarif/exception"
require "./sarif/notification"
require "./sarif/attachment"
require "./sarif/result"

# Run-level types
require "./sarif/artifact"
require "./sarif/invocation"
require "./sarif/conversion"
require "./sarif/version_control_details"
require "./sarif/run_automation_details"
require "./sarif/special_locations"
require "./sarif/external_property_file_reference"
require "./sarif/external_property_file_references"
require "./sarif/external_properties"
require "./sarif/run"
require "./sarif/sarif_log"
require "./sarif/external_property_resolver"

# User API
require "./sarif/builder"
require "./sarif/validator"
require "./sarif/parser"
