require "spec_helper"
require "simple_agent_extension"
require "fixture"

module SimpleAgentExtension
  describe Distributor do
    before do
      @workspace = Fixture.dist_workspace
      @distributor = Distributor.new(dist_root: @workspace.dist_root)
    end
    after { @workspace.close }

    def dist_path(*parts)
      File.join(@workspace.dist_root, *parts)
    end

    def write_skill(package, metadata)
      dir = File.join(@workspace.source_root, package, "skill")
      FileUtils.mkdir_p(dir)
      File.write(File.join(dir, "SKILL.md"), "---\ndescription: #{package}\n---\nbody\n")
      File.write(File.join(dir, "metadata.yaml"), metadata)
    end

    def extensions
      Collector.source(root: @workspace.source_root).extensions
    end

    describe "#distribute" do
      describe "with a skill that needs no Agent" do
        before do
          File.symlink("references", File.join(@workspace.source_root, "portable", "skill", "shortcuts"))
          FileUtils.mkdir_p(dist_path("stale"))
          @written, @skipped = @distributor.distribute(extensions)
        end

        it "replaces the dist root with the skill under its name" do
          assert { @written == [dist_path("portable")] }
          assert { @skipped.empty? }
          assert { Dir.children(@workspace.dist_root) == ["portable"] }
        end

        it "writes name first and lets static.common win over frontmatter" do
          metadata, body = Frontmatter.parse(File.read(dist_path("portable", "SKILL.md")))

          assert {
            metadata.to_a == [
              ["name", "portable"],
              ["description", "Portable skill for every Agent."],
              ["license", "MIT"]
            ]
          }
          assert { body == "# Portable\n\nSee [guide](references/guide.md), [shortcut](shortcuts/guide.md), and [settings](.config/settings).\n" }
        end

        it "copies bundled files and leaves metadata.yaml out" do
          assert { File.read(dist_path("portable", ".config/settings")) == "safe-mode: true\n" }
          assert { File.read(dist_path("portable", "shortcuts", "guide.md")) == "# Guide\n" }
          assert { !File.exist?(dist_path("portable", "metadata.yaml")) }
        end
      end

      describe "with extensions that are not skills" do
        it "ignores them" do
          agent = File.join(@workspace.source_root, "agent-only", "agent")
          FileUtils.mkdir_p(agent)
          File.write(File.join(agent, "agent-only.md"), "agent\n")

          written, skipped = @distributor.distribute(extensions)

          assert { written == [dist_path("portable")] }
          assert { skipped.empty? }
        end
      end

      describe "with skills that need an Agent" do
        it "skips each one with its reasons" do
          write_skill("limited", "deploy_to: opencode\n")
          write_skill("adaptive", "adaptive:\n  permissions:\n    read: allow\n")
          write_skill("agent-static", "static:\n  agents:\n    copilot:\n      user-invocable: false\n")

          written, skipped = @distributor.distribute(extensions)

          assert { written == [dist_path("portable")] }
          assert {
            skipped.to_h { |skip| [skip.extension.package, skip.reasons] } == {
              "adaptive" => ["adaptive fields need an Agent: permissions"],
              "agent-static" => ["Agent-specific static metadata: copilot"],
              "limited" => ["deploy_to limits it to opencode"]
            }
          }
        end
      end
    end

    describe ".validate_dist_root!" do
      def validate(dist_root, source_root: @workspace.source_root, working_directory: @workspace.root)
        Distributor.validate_dist_root!(
          dist_root: dist_root,
          source_root: source_root,
          build_root: @workspace.build_root,
          working_directory: working_directory
        )
      end

      describe "when the dist root is beside the inputs" do
        it "accepts it" do
          assert { validate(@workspace.dist_root).nil? }
        end
      end

      describe "when the dist root holds the source root" do
        it "rejects it" do
          error = assert_raises(Distributor::InvalidDistributionRoot) { validate(@workspace.root) }
          assert { error.message.include?("source root") }
        end
      end

      describe "when the dist root is the build root" do
        it "rejects it" do
          error = assert_raises(Distributor::InvalidDistributionRoot) { validate(@workspace.build_root) }
          assert { error.message.include?("build root") }
        end
      end

      describe "when the dist root is the working directory" do
        it "rejects it" do
          repository = File.join(@workspace.root, "repository")
          error = assert_raises(Distributor::InvalidDistributionRoot) { validate(repository, working_directory: repository) }
          assert { error.message.include?("working directory") }
        end
      end

      describe "when the source root does not exist" do
        it "rejects the run" do
          error = assert_raises(Distributor::InvalidDistributionRoot) {
            validate(@workspace.dist_root, source_root: File.join(@workspace.root, "missing"))
          }
          assert { error.message.include?("source root does not exist") }
        end
      end
    end
  end
end
