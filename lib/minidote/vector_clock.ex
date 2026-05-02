defmodule Vectorclock do

  @moduledoc """

  This module provides some functions that are crucial for creating and manipulating vector clocks. Vector clocks are fundamentals to track causality of the system.

    - new(): Initializes an empty vector clock.
    - init_vector_clocks(): Initializes the vector clock with a list of known servers by using :global module.
    - increment(): Increments the clock value for a given key.
    - get(): Retrieves the clock value for a given key.
    - leq(): Determines if one vector clock is less than or equal to another.
    - concurrent?(): Checks whether two vector clocks are concurrent.
    - merge(): Merges two vector clocks by taking the maximum for each.
  """

  @spec new() :: map()
  def new() do
    %{}
  end

  @spec init_vector_clocks(map()) :: {map(), list(atom())}
  def init_vector_clocks(vc) do
    {:ok, server_list} =
      LinkLayer.all_nodes(
        :global.whereis_name(to_string(:link_layer_server) <> "_" <> to_string(node()))
      )

    server_list_updated =
      Enum.filter(server_list, fn x ->
        !String.contains?(to_string(x), "link_layer_server") and
          String.contains?(to_string(x), "server")
      end)

    vc_new = init_vector_clocks_recur(server_list_updated, vc)
    {vc_new, server_list_updated}
  end

  @spec init_vector_clocks_recur(list(atom()), map()) :: map()
  def init_vector_clocks_recur(server_list, vc) do
    if(length(server_list) == 0) do
      vc
    else
      # Puts the given value under key unless the entry key already exists in map. https://hexdocs.pm/elixir/1.12/Map.html#put_new/3
      vc_new = Map.put_new(vc, hd(server_list), 0)
      init_vector_clocks_recur(tl(server_list), vc_new)
    end
  end

  @spec increment(map(), atom()) :: map()
  def increment(vc, p) do
    Map.update(vc, p, 1, fn existing_value -> existing_value + 1 end)

    # Important!!! 3rd argument must be 1 because if the requested key is not found it will be added to the map with this value.
    # So, everytime when we add a new process clock to the it will start from 1.
  end

  @spec get(map(), atom()) :: integer()
  def get(vc, p) do
    Map.get(vc, p, 0)
  end

  @spec leq(map(), map()) :: boolean()
  def leq(vectorclock1, vectorclock2) do
    # Def: for all i. vc1[i] <= vc2[i]
    Enum.all?(vectorclock1, fn {k, v} -> v <= Map.get(vectorclock2, k, 0) end)
  end

  @spec concurrent?(map(), map()) :: boolean()
  def concurrent?(vc1, vc2) do
    !(leq(vc1, vc2) || leq(vc2, vc1))
  end

  @spec merge(map(), map()) :: map()
  def merge(vc1, vc2) do
    Map.merge(
      vc1,
      vc2,
      fn _pid, value1, value2 -> max(value1, value2) end
    )
  end
end
