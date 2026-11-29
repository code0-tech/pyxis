# frozen_string_literal: true

module Pyxis
  module ManagedVersioning
    class ComponentComparer
      attr_reader :first_info, :second_info

      def initialize(first_info, second_info)
        @first_info = first_info
        @second_info = second_info
      end

      def execute
        first_component_versions = first_info.execute
        second_component_versions = second_info.execute

        return nil if first_component_versions.nil? || second_component_versions.nil?

        ([:reticulum] + Project.components).to_h do |component|
          [
            component,
            {
              project: Project.get_project(component),
              first_version: first_component_versions[component],
              second_version: second_component_versions[component],
            }
          ]
        end
      end
    end
  end
end
