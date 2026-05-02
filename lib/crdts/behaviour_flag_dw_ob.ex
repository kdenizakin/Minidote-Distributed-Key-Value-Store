defmodule DW_Flag_OB do
  @behaviour CRDT

    @moduledoc """
      Documentation for DW_Flag_OB.

      A operation-based disable wins flag CRDT.
      The flag is a boolean value. This value represents disabled or enabled states.
      In terms of CRDTs, the flag update operations are not commutative since enable -> disable and disable -> enable doesn't mean the same.
      Therefore, this module defines disable-wins approach where two concurrent disable and enable always leave the flag value in disable state (or false).

      Reference:
      AntidoteDB link: https://github.com/AntidoteDB/antidote/tree/master/apps/antidote_crdt
    """

  @spec new() :: {[integer()], [integer()]}
  def new() do
    {[], []}
  end

  @spec value({[integer()], [integer()]}) :: boolean()
  def value({enable_list, disable_list}) do
    if(disable_list == [] and enable_list != []) do
      true
    else
      false
    end
  end

  @spec downstream({:enable | :disable, any()}, {[integer()], [integer()]}) ::
          {:ok, {:update, {[integer()], [integer()], [integer()]}}}
  def downstream({:enable, _element}, state = {enable_list, disable_list}) do
    unique_id = System.unique_integer()
    seen = enable_list ++ disable_list
    {:ok, {:update, {seen, [unique_id], []}}}
  end

  def downstream({:disable, _element}, state = {enable_list, disable_list}) do
    unique_id = System.unique_integer()
    seen = enable_list ++ disable_list
    {:ok, {:update, {seen, [], [unique_id]}}}
  end

  @spec update({:update, {[integer()], [integer()], [integer()]}}, {[integer()], [integer()]}) ::
          {:ok, {[integer()], [integer()]}}
  def update({:update, {seen_list, new_enable_list, new_disable_list}}, state = {enable_list, disable_list}) do
    final_enable_list = (enable_list ++ new_enable_list) -- seen_list
    final_disable_list = (disable_list ++ new_disable_list) -- seen_list

    IO.puts("Enable set crdt module: #{inspect(final_enable_list)}")
    IO.puts("Disable set crdt module: #{inspect(final_disable_list)}")

    {:ok, {final_enable_list, final_disable_list}}
  end

  @spec equal({[integer()], [integer()]}, {[integer()], [integer()]}) :: boolean()
  def equal(flag_1, flag_2) do
    flag_1 == flag_2
  end

end
