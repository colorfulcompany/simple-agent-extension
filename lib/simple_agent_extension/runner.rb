require "fileutils"

module SimpleAgentExtension
  # Coordinates source collection, compilation, and deployment for one
  # source and build roots. Entry points configure these boundaries explicitly.
  class Runner
    # @param [String] source_root source package root
    # @param [String] build_root compiled artifact root
    # @param [AgentRegistry] agent_registry configured deployment targets
    def initialize(source_root:, build_root:, agent_registry: AgentRegistry.default)
      @source_root = source_root
      @build_root = build_root
      @agent_registry = agent_registry
    end

    # @return [Array<String>]
    def packages
      source_extensions.map(&:package).uniq
    end

    # @return [Array<Hash>] name, description, and homepage of every Agent
    #   configured for this run. Description and homepage are nil when the
    #   Agent does not declare them.
    def agents
      @agent_registry.all.map do |agent|
        {name: agent.name, description: agent.description, homepage: agent.homepage}
      end
    end

    # Removes each selected Agent's whole artifact subtree, so artifacts whose
    # source package is gone cannot survive into the next deploy. Other
    # Agents' subtrees are left alone.
    #
    # @param [Array<String>] agents target names; all targets when empty
    # @return [Array<String>] Agent directories that existed and were removed
    def clean(agents: [])
      selected_agents(agents)
        .map { |agent| File.join(@build_root, agent.name) }
        .select { |dir| File.exist?(dir) }
        .each { |dir| FileUtils.rm_rf(dir) }
    end

    # Cleans the selected Agents first, so the build tree mirrors the current
    # source tree instead of accumulating every artifact ever compiled.
    #
    # @param [Array<String>] agents target names; all targets when empty
    # @return [Array<String>] directories written to the build tree
    def build(agents: [])
      targets = selected_agents(agents)
      extensions = source_extensions
      warn_unknown_deploy_to_names(extensions)
      clean(agents: agents)

      targets.flat_map { |agent|
        compiler = Compiler.new(agent: agent, build_root: @build_root)

        extensions.select { |extension| extension.deployable_to?(agent.name) }
          .map { |extension| compiler.compile(extension) }
      }
    end

    # @param [Array<String>] agents target names; all targets when empty
    # @param [Boolean] force deploy to an Agent whose config directory is absent
    # Results stay grouped by Agent so callers never have to read an Agent
    # name back out of a path. A skipped Agent and an Agent with no artifact
    # both appear as an empty array.
    #
    # @return [Hash{String => Array<Array(String, String)>}] source and
    #   destination pairs per Agent name
    def deploy(agents: [], force: false)
      selected_agents(agents).to_h { |agent|
        [agent.name, Deployer.new(agent: agent, build_root: @build_root).deploy(force: force)]
      }
    end

    # @param [Array<String>] agents target names; all targets when empty
    # @param [Boolean] force deploy to an Agent whose config directory is absent
    # @return [Array<Array>] compiled directories and deployed pairs per Agent
    def install(agents: [], force: false)
      [build(agents: agents), deploy(agents: agents, force: force)]
    end

    # Writes every source skill that needs no Agent as an Agent Skills
    # specification directory, then lists the dist root in skills.sh.json at
    # the repository root. The configured Agents play no part.
    #
    # @param [String] dist_root removed and rewritten
    # @param [String] repository_root where skills.sh.json lives; dist_root
    #   must not hold it
    # @return [Array(Array<String>, Array<Distributor::Skipped>, String, nil)]
    #   written directories, skipped skills, and the skills.sh.json path, nil
    #   when dist_root lies outside repository_root
    # @raise [Distributor::InvalidDistributionRoot] before anything is removed
    def dist(dist_root:, repository_root: Dir.pwd)
      Distributor.validate_dist_root!(
        dist_root: dist_root,
        source_root: @source_root,
        build_root: @build_root,
        working_directory: repository_root
      )
      written, skipped = Distributor.new(dist_root: dist_root).distribute(source_extensions)

      [written, skipped, SkillsShConfig.new(repository_root: repository_root).add(dist_root)]
    end

    private

    def source_extensions
      Collector.source(root: @source_root).extensions
    end

    # `deploy_to` names a destination, not a guarantee, so a name no Agent
    # answers to is reported and then treated as matching nothing. Strict
    # rejection waits until source metadata is validated up front.
    #
    # Names are checked against every configured Agent, not the run's
    # selection, so narrowing a run does not turn a valid name into a warning.
    #
    # @param [Array<Extensions::Base>] extensions
    def warn_unknown_deploy_to_names(extensions)
      extensions.each do |extension|
        Array(extension.deploy_to).reject { |name| @agent_registry.include?(name) }
          .each { |name| warn "unknown agent name in deploy_to: #{name} (#{extension.package}/#{extension.type})" }
      end
    end

    # @param [Array<String>] agents requested names; all targets when empty
    # @return [Array<AgentBase>]
    # @raise [UnknownAgentName] when a requested name is not configured
    def selected_agents(agents)
      names = Array(agents).reject { |name| name.to_s.empty? }.map(&:to_s).uniq
      return @agent_registry.all if names.empty?

      names.map { |name| @agent_registry.fetch(name) }
    end
  end
end
