require "json"

module SimpleAgentExtension
  # Lists the dist root in `paths` of skills.sh.json at the repository root, so
  # `npx skills add owner/repo` finds the distributed skills among everything
  # else the repository holds. Other entries and keys are kept.
  #
  # https://github.com/vercel-labs/skills/blob/7a5e920bead4b1039a6d6df5d7e1163b7b09423a/src/skills-sh-config.ts
  class SkillsShConfig
    # Read by the skills CLI at the repository root.
    FILE_NAME = "skills.sh.json"

    attr_reader :path

    # @param [String] repository_root where skills.sh.json lives
    def initialize(repository_root:)
      @repository_root = File.expand_path(repository_root)
      @path = File.join(@repository_root, FILE_NAME)
    end

    # @param [String] dist_root
    # @return [String, nil] path of skills.sh.json; nil when dist_root lies
    #   outside the repository, which the skills CLI cannot reach
    def add(dist_root)
      dist_root = File.expand_path(dist_root)
      return unless Distributor.within?(@repository_root, dist_root)

      config = File.exist?(@path) ? JSON.parse(File.read(@path)) : {}
      paths = config.fetch("paths", [])
      unless paths.any? { |existing| File.expand_path(existing, @repository_root) == dist_root }
        config["paths"] = paths + ["./#{dist_root.delete_prefix("#{@repository_root}/")}"]
        File.write(@path, "#{JSON.pretty_generate(config)}\n")
      end

      @path
    end
  end
end
