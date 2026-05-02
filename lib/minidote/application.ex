defmodule Minidote.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false
  use Application
  require Logger

  @impl true
  def start(_type, _args) do
    Logger.notice("#{node()}: Starting minidote application")
    # Change the secret Elixir cookie if given as environment variable:
    change_cookie()

    children = [
      %{
        id: :minidote_server,
        start: {Minidote.Server, :start_link, [0, :minidote_server]}
      }
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Minidote.Supervisor]
    {:ok, pid} = Supervisor.start_link(children, opts)

    # After started, we can query the supervisor for information
    Supervisor.count_children(pid)
    # IO.inspect("count_children does not work?")

    {:ok, pid}
  end

  def change_cookie do
    case result = :os.getenv(~c"ERLANG_COOKIE") do
      false -> :ok
      cookie -> :erlang.set_cookie(node(), :erlang.list_to_atom(cookie))
    end
  end
end
