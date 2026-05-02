defmodule LinkLayerDistr do
  use GenServer
  require Logger
  # Callbacks

  @moduledoc """
    This implementation is responsible for message passing and dynamic node discovery in a distributed system.

    Provides:
    - Message sending between nodes using the :global modeule.
    - Connection to other nodes which are listed in a nodes.txt file. Servers are responsible to write their names to this folder with the write_server_name_to_file().
    Therefore, it also supports dynamic membership feature with the help of this file. When a new node starts, it attempts to read this file with os_or_app_env(),
    and try to connect to them. If connection is successful, it becomes part of the server cluster. When servers are terminated,
    others listen with :net_kernel.monitor_nodes(true, node_type: :all), so with :nodedown event this node is removed from the text file.

  """

  @spec start_link(any(), atom() | String.t()) ::
    {:ok, pid()} | {:error, {:already_started, pid()} | term()}
  def start_link(arg, name) do

    name_updated = to_string(name) <> "_" <> to_string(node())
    GenServer.start_link(__MODULE__, arg, name: {:global, name_updated})
  end

  @impl true
  # group name: :minidote
  @spec handle_call({:send, any(), pid()}, any(), map()) ::
        {:reply, :ok, map()}
  def init(group_name) do
    # initially, try to connect with other erlang nodes
    spawn_link(&find_other_nodes/0)

    # This line spawns a new process linked to the current one, which runs the find_other_nodes/0 function.
    # This is used for background node discovery and connection.

    members = :pg.get_members(group_name)
    #IO.puts("All the members in the cluster: #{inspect(members)}")
    {:ok, %{:group_name => group_name, :respond_to => :none}}
  end

  @impl true
  @spec handle_call({:send, any(), pid()}, any(), map()) :: {:reply, :ok, map()}
  def handle_call({:send, data, node}, _from, state) do
    GenServer.cast(node, {:remote, data})
    {:reply, :ok, state}
  end

  @impl true
  @spec handle_call({:register, pid()}, any(), map()) :: {:reply, :ok, map()}
  def handle_call({:register, r}, _from, state) do
    {:reply, :ok, %{state | :respond_to => r}}
  end

  @impl true
  @spec handle_call(:all_nodes, any(), map()) :: {:reply, {:ok, [atom()]}, map()}
  def handle_call(:all_nodes, _from, state) do
    members = :global.registered_names()
    #members = :pg.get_members(state[:group_name])
    {:reply, {:ok, members}, state}
  end

  @impl true
  @spec handle_call(:other_nodes, any(), map()) :: {:reply, {:ok, [pid()]}, map()}
  def handle_call(:other_nodes, _from, state) do
    members = :pg.get_members(state[:group_name])
    other_members = for n <- members, n !== self(), do: n
    {:reply, {:ok, other_members}, state}
  end

  @impl true
  @spec handle_call(:this_node, any(), map()) :: {:reply, {:ok, pid()}, map()}
  def handle_call(:this_node, _from, state) do
    {:reply, {:ok, self()}, state}
  end

  @impl true
  @spec handle_cast({:remote, any()}, map()) :: {:noreply, map()}
  def handle_cast({:remote, msg}, state) do
    send(state[:respond_to], msg)
    {:noreply, state}
  end

  @impl true
  @spec handle_info(any(), map()) :: {:noreply, map()}
  def handle_info(msg, state) do
    Logger.warning("Unhandled info message in link layer server: #{inspect(msg)}")
    {:noreply, state}
  end

  @spec find_other_nodes() :: :ok
  def find_other_nodes() do

    Logger.notice("Connecting #{node()} to other nodes: #{inspect(os_or_app_env("nodes.txt"))}")
    Logger.notice("Members are: #{inspect(:pg.get_members(:minidote))}")
    try_connect(os_or_app_env("nodes.txt"),500)
  end

  @spec try_connect([atom()], integer()) :: :ok
  defp try_connect(node, t) do
    nodes_file = "nodes.txt"
    {ping, pong} = :lists.partition(fn(n) -> :pong == :net_adm.ping(n) end, os_or_app_env(nodes_file))
    #for n <- ping do Logger.notice("Connected to node #{n}") end
    case t > 1000 do
      true ->
          for n <- pong do
            Logger.notice("Failed to connect #{node()} to node #{n}")
          end
      _ ->
          :ok
    end
    case pong do
       [] ->
           Logger.notice("Sucessfully connected nodes: #{inspect(Node.list())}")
      _ ->
          :timer.sleep(t)
          try_connect(pong, min(2 * t, 60000))
    end
    # :timer.sleep(t)
    # try_connect(pong, min(2 * t, 60000))
  end

  @spec write_server_name_to_file(atom(), String.t()) :: :ok
  def write_server_name_to_file(server_name, file_name) do
    server_name_str = Atom.to_string(server_name)

    case File.read(file_name) do
      {:ok, content} ->
        unless String.contains?(content, server_name_str) do
          File.write!(file_name, "," <> server_name_str, [:append])
          Logger.notice("Sucessfully written node: #{inspect(server_name)}")
        end

      {:error, _} ->
        File.write!(file_name, server_name_str)
        Logger.notice("There was an error while writing the node name: #{inspect(server_name)}")
    end
  end

  @spec delete_from_the_file(atom()) :: :ok
  def delete_from_the_file(node_name) do
    nodes_file = "nodes.txt"
    node_name = Atom.to_string(node_name)

    case File.read(nodes_file) do
      {:ok, content} ->
        new_content =
          content
          |> String.split(",", trim: true)
          |> Enum.reject(&(&1 == node_name))
          |> Enum.join(",")

        File.write!(nodes_file, new_content)
        IO.puts("Node name is successfully removed from the file: #{inspect(node_name)}")

      _ -> :ok
    end
    :ok
  end

  # def os_or_app_env() do
  #   # nodes = :string.tokens(:os.getenv(~c":minidote_server1,:minidote_server2", ~c""), ~c",")
  #   nodes = [:minidote_server1@localhost, :minidote_server2@localhost, :minidote_server3@localhost]
  #   # nodes = [:minidote_server1@localhost]
  #   # to confirm it's connected

  #   # case nodes do
  #   #   ~c"" ->
  #   #     :application.get_env(:minidote, :minidote_nodes, [])

  #   #   _ ->
  #   #     for n <- nodes do
  #   #       :erlang.list_to_atom(n)
  #   #     end
  #   # end
  #   nodes
  # end

  @spec os_or_app_env(String.t()) :: [atom()]
  def os_or_app_env(nodes_file_name) do

    nodes = case File.read(nodes_file_name) do
      {:ok, content} ->
        content
        |> String.split(",", trim: true)
        |> Enum.map(&String.to_atom/1)

      {:error, _err} ->
        []
    end
  end
end
