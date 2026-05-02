defmodule Tp_Set_SB do
  @behaviour CRDT

    @moduledoc """
      Documentation for Tp_Set_SB.

      A state-based Tp Set CRDT.

      This CRDT allows elements to be added and removed exactly once. Once removed,
      an element cannot be re-added. It tracks additions and deletions using separate sets.

      Reference papers:
      Marc Shapiro, Nuno Preguiça, Carlos Baquero, Marek Zawirski (2011)
      A comprehensive study of Convergent and Commutative Replicated Data Types
    """

  @spec new() :: {MapSet.t(any()), MapSet.t(any())}
  def new() do
    {MapSet.new(), MapSet.new()}
  end

  @spec value({MapSet.t(any()), MapSet.t(any())}) :: MapSet.t(any())
  def value({added_set, deleted_set}) do
    app_view = MapSet.difference(added_set, deleted_set)
  end

  @spec downstream({:add, any()}, {MapSet.t(any()), MapSet.t(any())}) ::
    {:ok, {MapSet.t(any()), MapSet.t(any())}}
  def downstream({:add, element}, {added_set, deleted_set}) do
    added_updated = MapSet.put(added_set, element)
    {:ok, {added_updated, deleted_set}}
  end

  @spec downstream({:delete, any()}, {MapSet.t(any()), MapSet.t(any())}) ::
        {:ok, {MapSet.t(any()), MapSet.t(any())}}
  def downstream({:delete, element}, {added_set, deleted_set}) do
    deleted_updated = MapSet.put(deleted_set, element)
    {:ok, {added_set, deleted_updated}}
  end

  @spec update({:update, {MapSet.t(any()), MapSet.t(any())}}, {MapSet.t(any()), MapSet.t(any())}) ::
    {:ok, MapSet.t(any()), {MapSet.t(any()), MapSet.t(any())}}
  def update({:update, update_sets = {up_add, up_del}}, {added_set, deleted_set}) do
      new_added = MapSet.union(added_set, up_add)
      new_deleted = MapSet.union(deleted_set, up_del)
      app_view = MapSet.difference(new_added, new_deleted)

      {:ok, app_view,{new_added, new_deleted}}
    end

end
