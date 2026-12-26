# frozen_string_literal: true

module Pyxis
  module Commands
    class Components < Thor
      include PermissionHelper

      desc 'info', 'Get the component versions for a reticulum build'
      method_option :build,
                    aliases: '-b',
                    desc: 'The build ID',
                    required: false,
                    type: :numeric
      method_option :container_tag,
                    aliases: '-c',
                    desc: 'The container tag excluding variant modifiers',
                    required: false,
                    type: :string
      def info
        if options[:build].nil? == options[:container_tag].nil?
          raise Pyxis::MessageError, 'Only one of build or container_tag must be given'
        end

        component_versions = ManagedVersioning::ComponentInfo.new(
          build_id: options[:build],
          container_tag: options[:container_tag]
        ).execute

        raise Pyxis::MessageError, 'This build does not exist' if component_versions.nil?

        result = 'Versions of each component'
        component_versions.each do |component, version|
          result += "\n#{component}: #{version}"
        end
        result
      end

      desc 'compare', 'Compare component versions of two reticulum builds'
      exclusive do
        at_least_one do
          method_option :first_build,
                        aliases: '-fb',
                        desc: 'The first build ID',
                        required: false,
                        type: :numeric
          method_option :first_container_tag,
                        aliases: '-fc',
                        desc: 'The first container tag excluding variant modifiers',
                        required: false,
                        type: :string
        end
      end
      exclusive do
        at_least_one do
          method_option :second_build,
                        aliases: '-sb',
                        desc: 'The second build ID',
                        required: false,
                        type: :numeric
          method_option :second_container_tag,
                        aliases: '-sc',
                        desc: 'The second container tag excluding variant modifiers',
                        required: false,
                        type: :string
        end
      end
      def compare
        comparison = ManagedVersioning::ComponentComparer.new(
          ManagedVersioning::ComponentInfo.new(
            build_id: options[:first_build],
            container_tag: options[:first_container_tag]
          ),
          ManagedVersioning::ComponentInfo.new(
            build_id: options[:second_build],
            container_tag: options[:second_container_tag]
          )
        ).execute

        raise Pyxis::MessageError, 'One of the builds does not exist' if comparison.nil?

        result = 'Comparison of each component'
        comparison.each do |component, component_comparison|
          commit_range = Presenter::CommitRange.new(
            component_comparison[:project],
            component_comparison[:first_version],
            component_comparison[:second_version]
          ).as_markdown
          result += "\n#{component}: #{commit_range}"
        end
        result
      end

      desc 'build', 'Start a reticulum build with specific versions'
      method_option :aquila_sha, desc: 'Commit SHA of aquila to build', type: :string
      method_option :sagittarius_sha, desc: 'Commit SHA of sagittarius to build', type: :string
      method_option :sculptor_sha, desc: 'Commit SHA of sculptor to build', type: :string
      method_option :taurus_sha, desc: 'Commit SHA of taurus to build', type: :string
      method_option :velorum_sha, desc: 'Commit SHA of velorum to build', type: :string
      method_option :branch, desc: 'Branch name to search in all components', type: :string
      def build
        assert_executed_by_known_team_member!

        version_overrides = {
          aquila: options[:aquila_sha] || commit_sha_at_branch(:aquila, options[:branch]),
          sagittarius: options[:sagittarius_sha] || commit_sha_at_branch(:sagittarius, options[:branch]),
          sculptor: options[:sculptor_sha] || commit_sha_at_branch(:sculptor, options[:branch]),
          taurus: options[:taurus_sha] || commit_sha_at_branch(:taurus, options[:branch]),
          velorum: options[:velorum_sha] || commit_sha_at_branch(:velorum, options[:branch]),
        }.compact

        pipeline = Pyxis::Services::CreateReticulumBuildService.new(version_overrides).execute

        raise Pyxis::MessageError, 'Failed to create pipeline' if pipeline.nil?

        "Created reticulum build at #{pipeline.web_url}"
      end

      desc 'update', 'Update a component in reticulum'
      method_option :component, aliases: '-c', desc: 'The component to update', required: true, type: :string
      def update
        assert_executed_by_schedule!

        updater(options[:component]).execute
      end

      desc 'list', 'List all available components'
      def list
        result = 'Available components:'
        Pyxis::Project.components.each do |project|
          result += "\n- #{project}"
        end
        result
      end

      desc 'get_version', 'Get the current version of a component in reticulum'
      method_option :component, aliases: '-c', desc: 'The component to check', required: true, type: :string
      def get_version # rubocop:disable Naming/AccessorMethodName
        current_version = updater(options[:component]).find_current_version
        puts "Current version of #{options[:component]}: #{current_version}"
      end

      no_commands do
        def updater(component)
          component_project_class = Pyxis::Project.const_get(component.capitalize)
          Pyxis::ManagedVersioning::ComponentUpdater.new(component_project_class)
        end

        def commit_sha_at_branch(component, branch)
          return nil if branch.nil?

          component_project_class = Pyxis::Project.get_project(component)
          GithubClient.octokit.branch(component_project_class.github_path, branch).commit.sha
        rescue Octokit::NotFound
          nil
        end
      end
    end
  end
end
