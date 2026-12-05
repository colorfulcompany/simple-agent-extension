require "fileutils"

module SimpleAgentExtension
  # Writes source skills as Agent Skills specification directories, the form
  # `npx skills add` installs and skills.sh lists:
  #
  #   <dist_root>/<name>/SKILL.md
  #   <dist_root>/<name>/<bundled files>
  #
  # No Agent is involved, so a skill that needs one is skipped. Whether a
  # skill meets the specification is left to the author and to tools such as
  # `npx skills` and `skills-ref validate`.
  class Distributor
    # --dist-root would remove the inputs or the working directory, or there
    # is no source to distribute.
    class InvalidDistributionRoot < Error; end

    # @param extension [Extensions::Base]
    # @param reasons [Array<String>] why the extension was not written
    Skipped = Data.define(:extension, :reasons)

    # The dist root is removed as a whole, so it must not hold the inputs or
    # the working directory. A dist root inside them removes nothing else and
    # is left to the author.
    #
    # @param [String] dist_root
    # @param [String] source_root must be an existing directory
    # @param [String] build_root
    # @param [String] working_directory
    # @return [nil]
    # @raise [InvalidDistributionRoot] when the source root is missing or the
    #   dist root holds any of the other roots
    def self.validate_dist_root!(dist_root:, source_root:, build_root:, working_directory:)
      unless File.directory?(source_root)
        raise InvalidDistributionRoot, "source root does not exist or is not a directory: #{source_root}"
      end

      dist_root = File.expand_path(dist_root)
      {
        "source root" => source_root,
        "build root" => build_root,
        "working directory" => working_directory
      }.each do |label, path|
        next unless within?(dist_root, File.expand_path(path))

        raise InvalidDistributionRoot, "--dist-root must not hold the #{label}: #{dist_root}"
      end
      nil
    end

    # @param [String] parent expanded path
    # @param [String] path expanded path
    # @return [Boolean] true when +path+ is +parent+ or lies under it
    def self.within?(parent, path)
      path == parent || path.start_with?(parent.end_with?("/") ? parent : "#{parent}/")
    end

    # @param [String] dist_root removed and rewritten on every run
    def initialize(dist_root:)
      @dist_root = File.expand_path(dist_root)
      @metadata_composer = MetadataComposer.new
    end

    # @param [Array<Extensions::Base>] extensions source extensions; anything
    #   but a skill is ignored
    # @return [Array(Array<String>, Array<Skipped>)] written directories and
    #   skipped skills
    def distribute(extensions)
      FileUtils.rm_rf(@dist_root)
      FileUtils.mkdir_p(@dist_root)
      written = []
      skipped = []

      extensions.select { |extension| extension.type == "skill" }.each do |extension|
        reasons = ineligibilities(extension)
        if reasons.empty?
          written << write(extension)
        else
          skipped << Skipped.new(extension: extension, reasons: reasons)
        end
      end

      [written, skipped]
    end

    # @param [Extensions::Base] extension
    # @return [Array<String>] empty when the skill needs no Agent
    def ineligibilities(extension)
      loader = extension.metadata_loader
      reasons = []
      reasons << "deploy_to limits it to #{extension.deploy_to.join(", ")}" if extension.deploy_to
      reasons << "adaptive fields need an Agent: #{loader.adaptive.keys.join(", ")}" unless loader.adaptive.empty?
      agents = loader.agent_static_names
      reasons << "Agent-specific static metadata: #{agents.join(", ")}" unless agents.empty?
      reasons
    end

    # @param [Extensions::Base] extension
    # @return [Metadata] entrypoint frontmatter < static.common < name
    def metadata(extension)
      common = @metadata_composer.common_static_fragments(
        frontmatter: extension.entrypoint_document.metadata,
        common_static: extension.metadata_loader.common_static
      )

      Metadata.from("name" => extension.name).merge(common).merge("name" => extension.name)
    end

    private

    def write(extension)
      dir = File.join(@dist_root, extension.name)
      FileUtils.cp_r(extension.dir, dir)
      FileUtils.rm_f(File.join(dir, MetadataLoader::FILENAME))
      File.write(File.join(dir, extension.entrypoint),
        Frontmatter.render(metadata(extension), extension.entrypoint_document.body))
      dir
    end
  end
end
