defmodule DockerBuild.DockerfileGeneratorTest do
  use ExUnit.Case, async: true
  alias DockerBuild.{Config, Dockerfile, DockerfileGenerator}

  defp release_stage(extra_config) do
    base_config =
      [app_name: :my_app, release_stage_base_image: "debian:bookworm"] ++ extra_config

    %Config{base_config: base_config, plugin_configs: []}
    |> Dockerfile.new()
    |> DockerfileGenerator.release_stage()
    |> Map.fetch!(:instructions)
  end

  defp index_of(instructions, instruction) do
    Enum.find_index(instructions, &match?({^instruction, _}, &1))
  end

  describe "release stage with the built-in release manager" do
    test "creates the app user and runs as its numeric UID before the CMD" do
      instructions = release_stage([])

      assert {"RUN", create_user} = Enum.find(instructions, &match?({"RUN", "groupadd" <> _}, &1))
      assert create_user =~ "groupadd --system --gid 10001 app"
      assert create_user =~ "useradd --system --uid 10001 --gid 10001"

      assert {"ENV", "RELEASE_TMP=/tmp"} in instructions
      assert {"ENV", "ERL_CRASH_DUMP=/tmp/erl_crash.dump"} in instructions
      assert {"ENV", "HOME=/tmp"} in instructions
      assert {"USER", "10001:10001"} in instructions

      # Release files are copied in as root, then the user is switched
      assert index_of(instructions, "COPY") < index_of(instructions, "USER")
      assert index_of(instructions, "USER") < index_of(instructions, "CMD")
      assert List.last(instructions) == {"CMD", ~s(["/opt/app/bin/my_app", "start"])}
    end

    test "runs as root when :run_as_root is true" do
      instructions = release_stage(run_as_root: true)

      refute index_of(instructions, "USER")
      refute {"ENV", "RELEASE_TMP=/tmp"} in instructions
    end
  end

  test "distillery releases still run as root" do
    instructions = release_stage(release_manager: :distillery)

    refute index_of(instructions, "USER")
    refute {"ENV", "RELEASE_TMP=/tmp"} in instructions
  end
end
