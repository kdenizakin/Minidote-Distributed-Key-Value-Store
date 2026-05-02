defmodule Set_AW_OB do
  @behaviour CRDT

    @moduledoc """
      Documentation for Set_AW_OP.

      An operation-based Add-Wins Set CRDT. As it is a add wins crdt, when there is a concurrent operation between add and delet the same element, it applies the add operation.
      It does so, by providing a unique integer and since the concurrent operation is not able to know the id it cannot delete this element

      Reference papers:
      Marc Shapiro, Nuno Preguiça, Carlos Baquero, Marek Zawirski (2011)
      A comprehensive study of Convergent and Commutative Replicated Data Types
    """

  @spec new() :: {MapSet.t(), MapSet.t()}
  def new() do
    {MapSet.new(), MapSet.new()}  # {added_set, deleted_set}
  end

  @spec value({MapSet.t({any(), any()}), MapSet.t()}) :: MapSet.t()
  def value({added_set, deleted_set}) do
    MapSet.difference(added_set, deleted_set)|> Enum.map(fn {_id, element} -> element end)|> MapSet.new()
  end

  @spec downstream({:add, any()}, any()) :: {:ok, {:add, integer(), any()}}
  def downstream({:add, element}, _aw_state) do
    update = {:add, System.unique_integer(), element}
    {:ok, update}
  end

  @spec downstream({:delete, any()}, {MapSet.t({any(), any()}), MapSet.t()}) :: {:ok, {:delete, MapSet.t({any(), any()})}}
  def downstream({:delete, element}, {added_set, _deleted_set}) do

    # update = if MapSet.member?(added_set, element) do
    #   matching_elements = MapSet.filter(added_set, fn el -> el === element end)
    #   update = {:delete, matching_elements}
    # else
    #   {:delete, MapSet.new()}
    # end

    matching_elements = MapSet.filter(added_set, fn {_id, el} -> el === element end)

    {:ok, {:delete, matching_elements}}
  end

  # here state is composed of add-set and the delete-set
  @spec update({:add, any(), any()}, {MapSet.t({any(), any()}), MapSet.t()}) :: {:ok, MapSet.t(), MapSet.t({any(), any()})}
  def update({:add, id, element}, {added_set, deleted_set}) do

    new_added = MapSet.put(added_set, {id, element})
    app_view = MapSet.difference(added_set,deleted_set)
    |> Enum.map(fn id_and_element ->
      only_element = if(is_tuple(id_and_element)) do
        {_id, element} = id_and_element
        element
      else
        id_and_element
      end
    end)
    |> MapSet.new()

    {:ok, app_view, new_added}
  end

  @spec update({:delete, MapSet.t()}, {MapSet.t({any(), any()}), MapSet.t()}) :: {:ok, MapSet.t(), MapSet.t()}
  def update({:delete, deleted_entries_set}, {added_set, deleted_set}) do
    new_deleted = MapSet.union(deleted_set, deleted_entries_set)

    # app_view = MapSet.difference(added_set,deleted_set)
    # |> Enum.map(fn id_and_element ->
    #   only_element = if(is_tuple(id_and_element)) do
    #     {_id, element} = id_and_element
    #     element
    #   else
    #     id_and_element
    #   end
    # end)
    # |> MapSet.new()

    app_view = MapSet.difference(added_set,new_deleted) |> Enum.map(fn {_id, element} -> element end) |> MapSet.new()
    {:ok, app_view, new_deleted}
  end

  def equal({added_set1, deleted_set1}, {added_set2, deleted_set2}) do
    MapSet.equal?(added_set1, added_set2) and MapSet.equal?(deleted_set1, deleted_set2)
  end

end
