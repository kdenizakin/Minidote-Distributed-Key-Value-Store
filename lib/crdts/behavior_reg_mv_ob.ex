defmodule Reg_MV_OB do

    @moduledoc """
        Operation-based Multi-Value Register (MV-Register) CRDT implementation.

        This CRDT allows concurrent assignments and stores all concurrent values.
        I think it is safe to say that Git software is using a similar approach that if there is a conflict in a file
        (2 developers changed the same file before pulling the changes) it preserves these two updates and returns them to the developer.
        After that point developer is responsible to resolve these conflicts.

        It's using vector clocks to track causality.

        Reference papers:
        Marc Shapiro, Nuno Preguiça, Carlos Baquero, Marek Zawirski (2011)
        A comprehensive study of Convergent and Commutative Replicated Data Types
    """

    @spec new() :: {map(), [{map(), any()}]}
    def new() do
        new(:hello_world_multi_value)
    end

    @spec new(any()) :: {map(), [{map(), any()}]}
    def new(initial_value) do
        {new_clock, server_list_updated} = Vectorclock.init_vector_clocks(Vectorclock.new())
        IO.puts("DEBUG: #{inspect(new_clock)}")
        clock_incremented = Vectorclock.increment(new_clock, node())
        values = [{clock_incremented, initial_value}]
        {clock_incremented, values}
    end

    @spec value([{map(), any()}]) :: [any()]
    def value(values) do
        app_view = Enum.map(values, fn {c,v} -> v end)
    end

    @spec downstream({:set, any()}, {map(), [{map(), any()}]}) :: {:ok, {:update, {map(), any()}}}
    def downstream({:set, value}, state = {clock, values}) do
        new_clock = Vectorclock.increment(clock, node())
        update = {new_clock, value}
        {:ok, {:update, update}}
    end

    @spec update({:update, {map(), any()}}, {map(), [{map(), any()}]}) :: {:ok, {map(), [{map(), any()}]}}
    def update({:update, {update_clock, value}}, state = {clock, values}) do
        IO.puts("")
        IO.puts("")
        IO.puts("CONCURRENT?: #{inspect(Vectorclock.concurrent?(update_clock, clock))}")
        IO.puts("update_clock: #{inspect(update_clock)} current_clock: #{inspect(clock)}")
        IO.puts("Vectorclock.leq(update_clock, clock): #{inspect(Vectorclock.leq(update_clock, clock))}")
        IO.puts("")
        IO.puts("")

        if Vectorclock.leq(update_clock, clock) do
            {:ok, state}
        else
            merged_clock = Vectorclock.merge(clock, update_clock)
            partial_values = Enum.reject(values, fn {c, v} -> Vectorclock.leq(c, update_clock) end) # this line rejects the values that are written before the coming message,
            # so it trims the previous messages. Therefore, the final value will be the causal last one.
            new_values = [{update_clock, value} | partial_values]
            {:ok, {merged_clock, new_values}}
        end
    end

end
