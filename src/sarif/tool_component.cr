require "json"

module Sarif
  # A component of an analysis tool (driver or extension).
  #
  # The `driver` is the primary tool; `extensions` are plugins or add-ons.
  # Contains the tool's rules, notifications, and metadata.
  #
  # See: [SARIF 2.1.0 §3.19](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html#_Toc34317533)
  class ToolComponent
    include JSON::Serializable

    property name : String

    property version : String? = nil

    property guid : String? = nil

    @[JSON::Field(key: "semanticVersion")]
    property semantic_version : String? = nil

    @[JSON::Field(key: "dottedQuadFileVersion")]
    property dotted_quad_file_version : String? = nil

    @[JSON::Field(key: "releaseDateUtc")]
    property release_date_utc : String? = nil

    @[JSON::Field(key: "downloadUri")]
    property download_uri : String? = nil

    @[JSON::Field(key: "informationUri")]
    property information_uri : String? = nil

    @[JSON::Field(key: "organization")]
    property organization : String? = nil

    property product : String? = nil

    @[JSON::Field(key: "productSuite")]
    property product_suite : String? = nil

    @[JSON::Field(key: "shortDescription")]
    property short_description : MultiformatMessageString? = nil

    @[JSON::Field(key: "fullDescription")]
    property full_description : MultiformatMessageString? = nil

    @[JSON::Field(key: "fullName")]
    property full_name : String? = nil

    property language : String? = nil

    @[JSON::Field(key: "globalMessageStrings")]
    property global_message_strings : Hash(String, MultiformatMessageString)? = nil

    property rules : Array(ReportingDescriptor)? = nil

    property notifications : Array(ReportingDescriptor)? = nil

    property taxa : Array(ReportingDescriptor)? = nil

    property contents : Array(ToolComponentContent)? = nil

    @[JSON::Field(key: "isComprehensive")]
    property is_comprehensive : Bool? = nil

    @[JSON::Field(key: "localizedDataSemanticVersion")]
    property localized_data_semantic_version : String? = nil

    @[JSON::Field(key: "minimumRequiredLocalizedDataSemanticVersion")]
    property minimum_required_localized_data_semantic_version : String? = nil

    @[JSON::Field(key: "associatedComponent")]
    property associated_component : ToolComponentReference? = nil

    @[JSON::Field(key: "translationMetadata")]
    property translation_metadata : TranslationMetadata? = nil

    @[JSON::Field(key: "supportedTaxonomies")]
    property supported_taxonomies : Array(ToolComponentReference)? = nil

    property locations : Array(ArtifactLocation)? = nil

    @[JSON::Field(key: "properties")]
    property properties : PropertyBag? = nil

    def initialize(@name : String, @version : String? = nil, @guid : String? = nil,
                   @semantic_version : String? = nil, @organization : String? = nil,
                   @product : String? = nil, @full_name : String? = nil,
                   @short_description : MultiformatMessageString? = nil,
                   @full_description : MultiformatMessageString? = nil,
                   @language : String? = nil,
                   @rules : Array(ReportingDescriptor)? = nil,
                   @notifications : Array(ReportingDescriptor)? = nil,
                   @taxa : Array(ReportingDescriptor)? = nil,
                   @contents : Array(ToolComponentContent)? = nil,
                   @information_uri : String? = nil,
                   @download_uri : String? = nil,
                   @dotted_quad_file_version : String? = nil,
                   @release_date_utc : String? = nil,
                   @product_suite : String? = nil,
                   @is_comprehensive : Bool? = nil,
                   @localized_data_semantic_version : String? = nil,
                   @minimum_required_localized_data_semantic_version : String? = nil,
                   @associated_component : ToolComponentReference? = nil,
                   @translation_metadata : TranslationMetadata? = nil,
                   @supported_taxonomies : Array(ToolComponentReference)? = nil,
                   @global_message_strings : Hash(String, MultiformatMessageString)? = nil,
                   @locations : Array(ArtifactLocation)? = nil,
                   @properties : PropertyBag? = nil)
    end

    # Finds the rule that `reference_id` identifies, or nil when there is none.
    #
    # An exact `id` equality is the primary identification, so it wins over the
    # hierarchical form (`"CA5350"` matching `"CA5350/md5"`) no matter which
    # descriptor comes first in `rules`.
    #
    # See: [SARIF 2.1.0 §3.52.4](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html#_Toc34317871)
    def find_rule(reference_id : String) : ReportingDescriptor?
      return unless descriptors = rules
      if exact = descriptors.find { |r| r.id == reference_id }
        return exact
      end

      # Every possible parent must end at the same byte boundary.
      boundary = reference_id.to_slice.rindex('/'.ord.to_u8) || return
      return if boundary.zero? || boundary == reference_id.bytesize - 1
      descriptors.find { |r| r.id.bytesize == boundary && reference_id.starts_with?(r.id) }
    end
  end
end
