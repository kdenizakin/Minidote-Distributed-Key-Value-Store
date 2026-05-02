defmodule Tp_Set_Expanded_SB do
  @behaviour CRDT

    @moduledoc """
      Documentation for Tp_Set_Expanded_SB.

      A state-based Tp Set Expanded CRDT.

      This CRDT allows elements to be added and removed.
      Once an element removed, different than normal TP set, this element can be added again.
      It saolves that by using ids. Each element has a unique id, so even though delete set has that element it can still be re-added.


      Reference papers:
      Marc Shapiro, Nuno Preguiça, Carlos Baquero, Marek Zawirski (2011)
      A comprehensive study of Convergent and Commutative Replicated Data Types
    """

  @spec new() :: {MapSet.t(), MapSet.t()}
  def new() do
    {MapSet.new(), MapSet.new()}
  end

  @spec value({MapSet.t({integer(), any()}), MapSet.t({integer(), any()})}) :: MapSet.t(any())
  def value({added_set, deleted_set}) do
    app_view = MapSet.difference(added_set,deleted_set) |> Enum.map(fn {_id, element} -> element end) |> MapSet.new()
  end

  @spec downstream({:add, any()}, {MapSet.t({integer(), any()}), MapSet.t({integer(), any()})}) ::
        {:ok, {MapSet.t({integer(), any()}), MapSet.t({integer(), any()})}}
  def downstream({:add, element}, {added_set, deleted_set}) do
    assigned_id = System.unique_integer()
    add_update = MapSet.put(added_set, {assigned_id, element})
    {:ok, {add_update, deleted_set}}
  end

  @spec downstream({:delete, any()}, {MapSet.t({integer(), any()}), MapSet.t({integer(), any()})}) ::
      {:ok, {MapSet.t({integer(), any()}), MapSet.t({integer(), any()})}}
  def downstream({:delete, element}, {added_set, deleted_set}) do
    matching_elements = MapSet.filter(added_set, fn {_id, el} -> el === element end)
    del_update = MapSet.union(deleted_set, matching_elements)
    {:ok, {added_set, del_update}}
  end

  @spec update({:update, {MapSet.t({integer(), any()}), MapSet.t({integer(), any()})}}, {MapSet.t({integer(), any()}), MapSet.t({integer(), any()})}) ::
    {:ok, MapSet.t(any()), {MapSet.t({integer(), any()}), MapSet.t({integer(), any()})}}
  def update({:update, update_sets = {up_add, up_del}}, {added_set, deleted_set}) do
      new_added = MapSet.union(added_set, up_add)
      new_deleted = MapSet.union(deleted_set, up_del)
      app_view = MapSet.difference(new_added,new_deleted) |> Enum.map(fn {_id, element} -> element end) |> MapSet.new()

      {:ok, app_view,{new_added, new_deleted}}
  end

end
