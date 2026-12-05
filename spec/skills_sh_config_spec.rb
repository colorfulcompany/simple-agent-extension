require "spec_helper"
require "simple_agent_extension"
require "json"
require "tmpdir"

module SimpleAgentExtension
  describe SkillsShConfig do
    before do
      @repository_root = Dir.mktmpdir
      @config = SkillsShConfig.new(repository_root: @repository_root)
      @config_path = File.join(@repository_root, "skills.sh.json")
    end

    after do
      FileUtils.remove_entry(@repository_root)
    end

    describe "#add" do
      describe "when skills.sh.json is absent" do
        it "creates it with the dist root as the only path" do
          path = @config.add(File.join(@repository_root, "dist"))

          assert { path == @config_path }
          assert { JSON.parse(File.read(@config_path)) == {"paths" => ["./dist"]} }
        end
      end

      describe "when skills.sh.json holds other paths and keys" do
        it "appends the dist root and keeps the rest" do
          File.write(@config_path, JSON.generate("paths" => ["./skills"], "owner" => "team"))

          @config.add(File.join(@repository_root, "out", "dist"))

          assert { JSON.parse(File.read(@config_path)) == {"paths" => ["./skills", "./out/dist"], "owner" => "team"} }
        end
      end

      describe "when skills.sh.json already lists the dist root in another spelling" do
        it "leaves the file untouched" do
          File.write(@config_path, '{"paths": ["./dist/"]}')

          @config.add(File.join(@repository_root, "dist"))

          assert { File.read(@config_path) == '{"paths": ["./dist/"]}' }
        end
      end

      describe "when the dist root is outside the repository" do
        it "writes nothing" do
          Dir.mktmpdir do |outside|
            assert { @config.add(File.join(outside, "dist")).nil? }
          end
          assert { !File.exist?(@config_path) }
        end
      end
    end
  end
end
