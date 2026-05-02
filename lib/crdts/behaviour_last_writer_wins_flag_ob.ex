defmodule LWW_Flag_OB do
  @behaviour CRDT

  @moduledoc """
    An operation based Last-Writer-Wins flag CRDT.

    Every operation is stored in a list with its timestamp.
    The update opeartion adds the value with its timestamp to the list.
    The value function determines according to the latest timestamp of these stored operations. That's how the update conflict is resolved.

    Reference: https://www.numberanalytics.com/blog/last-writer-wins-distributed-systems
  """

  @spec new() :: [{:enabled | :disabled, integer()}]
  def new do
    []
  end

  @spec value([{atom(), integer()}]) :: boolean()
  def value(state) do
    if(state == []) do
      false
    else
      {last_value, _timestamp} = Enum.max_by(state, fn {_val, timestamp} -> timestamp end) # https://hexdocs.pm/elixir/1.12/Enum.html#max_by/4
      if last_value == :enabled do
        true
      else
        false
      end
    end
  end

  @spec downstream({:enable, any()}, list()) :: {:ok, {:update, {:enabled | :disabled, integer()}}}
  def downstream({:enable, _new_value}, _state) do
    timestamp = System.system_time(:millisecond)
    new_value = :enabled
    IO.puts("The timestamp: #{inspect(timestamp)}, the value: #{inspect(new_value)}")
    {:ok, {:update, {new_value, timestamp}}}
  end

  @spec downstream({:disable, any()}, list()) :: {:ok, {:update, {:disabled, integer()}}}
  def downstream({:disable, _new_value}, _state) do
    timestamp = System.system_time(:millisecond)
    new_value = :disabled
    IO.puts("The timestamp: #{inspect(timestamp)}, the value: #{inspect(new_value)}")
    {:ok, {:update, {new_value, timestamp}}}
  end

  @spec update({:update, {:enabled | :disabled, integer()}}, list()) :: {:ok, [{:enabled | :disabled, integer()}]}
  def update({:update, {value, timestamp}}, state) do
      {:ok, [{value, timestamp} | state]}
  end

  @spec equal(list(), list()) :: boolean()
  def equal(log1, log2) do
    Enum.sort(log1) == Enum.sort(log2)
  end
end
