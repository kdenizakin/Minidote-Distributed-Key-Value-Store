defmodule EW_Flag_OB do
  @behaviour CRDT

    @moduledoc """
      Documentation for EW_Flag_OB.

      A operation-based enable wins flag CRDT.

      The flag is a boolean value. This value represents disabled or enabled states.
      In terms of CRDTs, the flag update operations are not commutative since enable -> disable and disable -> enable doesn't mean the same.
      Therefore, this module defines enable-wins approach where two concurrent disable and enable always leave the flag value in enable state (or true).

      Reference:
      AntidoteDB link: https://github.com/AntidoteDB/antidote/tree/master/apps/antidote_crdt
    """

  @spec new() :: [integer()]
  def new() do
    []
  end

  @spec value([integer()]) :: boolean()
  def value(enable_list) do
    app_view = (enable_list != [])
  end

  @spec downstream({:enable, any()}, [integer()]) :: {:ok, {:update, {[integer()], [integer()]}}}
  def downstream({:enable, _element}, state) do
    unique_id = System.unique_integer()
    enable_update = {state, [unique_id]}
    {:ok, {:update, enable_update}}
  end

  @spec downstream({:disable, any()}, [integer()]) :: {:ok, {:update, {[integer()], [integer()]}}}
  def downstream({:disable, _element}, state) do
    disable_update = {state, []}
    {:ok, {:update, disable_update}}
  end

  @spec downstream({:reset, any()}, [integer()]) :: {:ok, {:update, {[integer()], [integer()]}}}
  def downstream({:reset, _element}, state) do
    reset_update = {state, []}
    {:ok, {:update, reset_update}}
  end

  @spec update({:update, {[integer()], [integer()]}}, [integer()]) :: {:ok, [integer()]}
  def update({:update, {seen_list, new_list}}, state) do
    final_list = (state ++ new_list) -- seen_list
    {:ok, final_list}
  end

  def equal(flag_1, flag_2) do
    flag_1 == flag_2
  end


end
