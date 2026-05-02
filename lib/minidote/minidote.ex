defmodule Minidote do
  require Logger

  @moduledoc """
    Minidote module is a client API for interacting with the system.

    connect_to_any_server(): It allows a client to connect the next node when the firstly connected node is terminated.

    It provides functions connect to distributed servers,
    read objects, and update entries on the servers.
  """

  # Key, Type, Bucket
  @type key :: {binary(), CRDT.t(), binary()}
  @type clock :: any()

  @spec start_link(atom()) :: {:ok, pid()} | {:error, any()}
  def start_link(server_name) do
    Minidote.Server.start_link(server_name)
  end

  @spec connect_to_any_server() :: atom() | :ok
  def connect_to_any_server() do
    servers_to_connect = Enum.filter(Node.list(), fn x -> !String.contains?(to_string(x), "link_layer_server") and String.contains?(to_string(x), "server") end)
    if(servers_to_connect != []) do hd(servers_to_connect) else [] end
  end

  @spec read_objects([key()], clock()) :: {:ok, [{key(), CRDT.value()}], clock()} | {:error, any()}
  def read_objects(objects, clock) do
    Logger.notice("#{node()}: read_objects(#{inspect objects}, #{inspect clock})")
    server_to_connect = connect_to_any_server()
    {key_all, current_app_view, vc} = if (server_to_connect != []) do
      IO.puts("here");
      {key_all, current_app_view, vc} = GenServer.call({:global, server_to_connect}, {:read_objects, objects, clock})
    else
      IO.puts("No server available!");
      {{}, %{}, %{}}
    end
    {:ok, [{key_all, current_app_view}], vc}
  end

  #([{{"K", :counter_pn_ob , "V"}, : increment , 41}], : ignore)
  @spec update_objects([{key(), atom(), any()}], clock()) :: {:ok, clock()} | {:error, any()}
  def update_objects(updates, clock) do
      Logger.notice("#{node()}: update_objects(#{inspect updates}, #{inspect clock})")
      server_to_connect = connect_to_any_server()
      if (server_to_connect != []) do
        result = GenServer.call({:global, server_to_connect}, {:update_objects, updates, clock})
        {:ok, result}
      else
        IO.puts("No server available!");
        {:noserver_available, %{}}
      end
    end

end
