defmodule Minidote.Client do
  require Logger

  def rco_broadcast() do
    Logger.notice("Sending message to server :minidote_server1 with pid() #{inspect(:global.whereis_name(:minidote_server1@localhost))}: hello")
    GenServer.call({:global, :minidote_server1@localhost}, {:rco_broadcast, "hello"})

    # Logger.notice("Sending message to server :minidote_server3 with pid() #{inspect(:global.whereis_name(:minidote_server3@localhost))}: haha")
    # GenServer.call({:global, :minidote_server3@localhost}, {:rco_broadcast, "haha"})


  end
end

# Minidote.Client.rco_broadcast()
