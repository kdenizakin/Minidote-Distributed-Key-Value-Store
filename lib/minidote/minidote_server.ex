defmodule Minidote.Server do
  use GenServer
  require Logger

  @moduledoc """
  This module is mainly responsiblr for key-value data storage. In order to do that GenServer module is being used.

  In the project this module is being executed by servers and each server has this key-value storage mechanism. When a client updates an entry this update
  is broadcasted via all other servers in the system. Thanks to that all servers "eventually" have the same state information, so when other clients
  read the updated entry from another server, they read the updated version.

  This broadcasting mechanism is performed via Causal Broadcast Algorithm and the responsible functions are:
    rco_broadcast_crdts(m, {global_name,app_view, pending, delivered, vc})
    rb_broadcast(vc, m, server_list, m_id, request_info)
    beb_broadcast(vc, m, server_list, request_info)
    rco_deliver_crdts(m, m_id, delivered, app_view)
    handle_cast({:rb_deliver_crdts, {{pk, node_name}, vcm, m_with_id}},{global_name, app_view, pending, delivered, vc}).

  This Causal Broadcast Alogithm also holds: undelivered messages and delivered message ids. They are crucial to track causal relationships and ensure
  correct ordering. Additionally, each update is delivered exactly once to the node, even if received multiple times
  (every node sends the message to all other nodes when they receive it).

  This system also supports CRDTs (Conflict Free Replicated Data Types) to resolve concurrent operations.
  Minidote Server module supports up to 8 CRDT operations.
  Updates that are coming from clients are processed using the CRDT’s downstream and update functions.
  Depending on the type of the CRDT (operation-based or state-based) the resulting effect or the operation directly are broadcasted
  to all other nodes.

  There is also Dynamic Membership feature:
    When a server starts, it tries to find other nodes and request their current state. To do that it uses: send_request_state_message() which sends a request
    to one node in the cluster. As a response, node sends its current state information.
    It monitors the cluster by using a text file (every node with a name "server" writes its name to that file) to connect to their BEAM VMs and
    by listening to "nodeup" and "nodedown" events. These events are coming from :net_kernel.monitor_nodes(true, node_type: :all).
    With these events (especially nodedown) the corresponding node name that is terminated
      is removed from the nodes.txt file. This file is being used by the LinkLayer module to find available BEAM VMs in the cluster.
    To send broadcast messages :global cluster is being used.

  Overall, this Minidote Server module is the most important component for a causally-consistent,
  eventually-consistent distributed system.
  """

  @type state() :: {atom(), map(), map(), list(), map()}
  # 1. global_name, 2. app_view, 3. pending, 4. delivered, 5. vector clock

  defp id_unique(), do: UUID.uuid4()
  # Generate a unique id. Here I did not use System.uniqueinteger() function because after some amount of messages, it does not create unique id that is not present in the delivered set,
  # so servers miss a single message. This single message miss causes them to have old vector clocks. Therefore, after some point they do not receive any messages from other servers.
  # However, this UUID.uuid4() seems to solve this problem.

  @spec start_link(atom(), atom()) :: {:ok, pid()} | {:error, term()}
  def start_link(arg, name) do
    GenServer.start_link(__MODULE__, %{global_name: name}, name: {:global, node()}) # returns {:ok, pid}
  end

  @impl true
  @spec init(map()) :: {:ok, {atom(), map(), map(), list(), map()}} | {:ok, tuple()}
  def init(global_name) do
    {:ok, pid_linklayer} = LinkLayerDistr.start_link(:minidote, :link_layer_server)

    if (String.contains?(to_string(node()), "server")) do
      LinkLayerDistr.write_server_name_to_file(node(), "nodes.txt")
      :timer.sleep(500) # Need to wait until this node connects to other BEAM VMs

      {app_view, pending, delivered, vc} = send_request_state_message_driver()
      :net_kernel.monitor_nodes(true, node_type: :all)

      :pg.start_link()
      :pg.join(:minidote, self())



      {:ok, {global_name, app_view, pending, delivered, vc}}
    else
      :net_kernel.monitor_nodes(true, node_type: :all)
      {:ok, {}}
    end
  end

  @spec send_request_state_message_driver() :: {map(), map(), list(), map()}
  def send_request_state_message_driver() do

    {:ok, server_list} = LinkLayer.all_nodes(:global.whereis_name(to_string(:link_layer_server) <> "_" <> to_string(node())))
    #server_list2 = LinkLayerDistr.os_or_app_env("nodes.txt")
    server_list_not_self = Enum.reject(server_list, fn s -> s == node() end) # except for self node.
    server_list_updated =
      Enum.filter(server_list_not_self, fn x ->
        !String.contains?(to_string(x), "link_layer_server") and
          String.contains?(to_string(x), "server")
      end)

    {app_view, pending, delivered, vc} = if server_list_updated != [] do
      send_request_state_message(hd(server_list_updated))
    else
      {%{}, %{}, [], Vectorclock.new()}
    end

    IO.puts("State obtained: #{inspect({app_view, pending, delivered, vc})}")
    {app_view, pending, delivered, vc}
  end

  @spec send_request_state_message(atom()) :: {map(), map(), list(), map()}
  def send_request_state_message(server_name) do
    IO.puts("ERROR??: #{server_name}")
    {app_view, pending, delivered, vc} = GenServer.call(:global.whereis_name(server_name), :request_state, 5000) # returns {app_view, pending, delivered, vc}
  end

  @spec handle_call(:request_state, any(), {atom(), map(), map(), list(), map()}) ::
          {:reply, { map(), map(), list(), map()}, {atom(), map(), map(), list(), map()}}
  @impl true
  def handle_call(:request_state, from, state = {global_name, app_view, pending, delivered, vc}) do

    {vc_initialized_fully, _server_list} = Vectorclock.init_vector_clocks(vc)
    #IO.puts("DEBUGGING NO 10001: #{inspect({global_name, app_view, pending, delivered, vc_initialized_fully})}")
    :timer.sleep(100)
    {:reply, {app_view, pending, delivered, vc_initialized_fully}, {global_name, app_view, pending, delivered, vc_initialized_fully}}
  end

  @spec handle_info({:nodedown, atom(), any()}, {atom(), map(), map(), list(), map()}) :: {:noreply, {atom(), map(), map(), map(), map()}}
  def handle_info({:nodedown, node_name, message}, state = {global_name, app_view, pending, delivered, vc}) do
    IO.puts("Node is down: #{inspect(node_name)}")
    #LinkLayerDistr.delete_from_the_file(node_name)
    :global.unregister_name(node_name)
    new_vc = Map.delete(vc, node_name)
    {:noreply, {global_name, app_view, pending, delivered, new_vc}}
  end

  @spec handle_info({:nodeup, atom(), any()}, {atom(), map(), map(), list(), map()}) ::
          {:noreply, {atom(), map(), map(), list(), map()}}
  def handle_info({:nodeup, node_name, message}, state = {global_name, app_view, pending, delivered, vc}) do
    IO.puts("Node is up: #{inspect(node_name)}")
    {:noreply, {global_name, app_view, pending, delivered, vc}}
  end

  @spec handle_call({:read_objects, [{any(), atom(), any()}], map() | :ignore}, any(), {atom(), map(), map(), list(), map()}) ::
        {:reply, {any(), any(), map()}, {atom(), map(), map(), list(), map()}}
  @impl true
  # Minidote.read_objects ([{"K", : counter_pn_ob , "V"}], clock )
  # {:ok,[{{"K",:antidote_crdt_counter_pn,"V"}, 42}],%{"minidote1@127.0.0.1": 1}}
  def handle_call({:read_objects, [key_all = {key, type, bucket}], clock}, from, state = {global_name, app_view, pending, delivered, vc}) do

    if(clock == :ignore or Vectorclock.leq(vc, clock)) do
      current_app_view = case type do
        :counter_pn_ob ->
          type_module = Counter_PN_OB
          current_app_view = Map.get(app_view, key_all, CRDT.new(type_module))
        :set_aw_ob ->
          type_module = Set_AW_OB
          {added_set, delete_set} = Map.get(app_view, key_all, CRDT.new(type_module))
          current_app_view_differenced = CRDT.value(type_module, {added_set, delete_set})
        :reg_mv_ob ->
          type_module = Reg_MV_OB
          {merged_vc_current, register_value_with_last_vc_current} = Map.get(app_view, key_all, CRDT.new(type_module))
          current_app_view_differenced = CRDT.value(type_module, register_value_with_last_vc_current)
        :tp_set_sb ->
          type_module = Tp_Set_SB
          {added_set, delete_set} = Map.get(app_view, key_all, CRDT.new(type_module))
          current_app_view_differenced = CRDT.value(type_module, {added_set, delete_set})
        :tp_set_expanded_sb ->
          type_module = Tp_Set_Expanded_SB
          {added_set, delete_set} = Map.get(app_view, key_all, CRDT.new(type_module))
          current_app_view_differenced = CRDT.value(type_module, {added_set, delete_set})
        :ew_flag_ob ->
          type_module = EW_Flag_OB
          tokens = Map.get(app_view, key_all, CRDT.new(type_module))
          enabled_or_disabled = CRDT.value(type_module, tokens)
        :dw_flag_ob ->
          type_module = DW_Flag_OB
          {enable_tokens,disable_tokens} = Map.get(app_view, key_all, CRDT.new(type_module))
          enabled_or_disabled = CRDT.value(type_module, {enable_tokens, disable_tokens})
        :lww_flag_ob ->
          type_module = LWW_Flag_OB
          state = Map.get(app_view, key_all, CRDT.new(type_module))
          CRDT.value(type_module, state)
      end
      {:reply, {key_all, current_app_view, vc}, {global_name, app_view, pending, delivered, vc}}

    else
      {:reply, {key_all, app_view, vc}, {global_name, app_view, pending, delivered, vc}}
    end
  end

  @spec handle_call(
  {:update_objects, [{key_all :: {any(), atom(), any()}, any(), any()}], map() | :ignore},
  any(), state_all :: {atom(), map(), map(), list(), map()}) :: {:reply, map(), {atom(), map(), map(), list(), map()}}
  @impl true
  #([{{"K", :counter_pn_ob , "V"}, :increment , 42}], : ignore)
  def handle_call({:update_objects, [{key_all = {key, type, bucket}, operation, argument}], clock}, from, state_all = {global_name,app_view, pending, delivered, vc}) do

    if(clock == :ignore or Vectorclock.leq(vc, clock)) do
    {app_view_updated, pending, delivered_updated, vc_new_incremented} = case type do
      :counter_pn_ob ->
        type_module = Counter_PN_OB
        current_app_view = Map.get(app_view, key_all, CRDT.new(type_module))
        {:ok, effect} = CRDT.downstream(type_module, {operation, argument}, current_app_view)
        message_to_broadcast = {key_all, effect, type_module} # here is important: it has to send the value with its id. It was the case in the simulation.
        {app_view_updated, pending, delivered_updated, vc_new_incremented} = rco_broadcast_crdts(message_to_broadcast, state_all)
        {app_view_updated, pending, delivered_updated, vc_new_incremented}

      :set_aw_ob ->
        type_module = Set_AW_OB
        current_app_view = Map.get(app_view, key_all, CRDT.new(type_module))
        {:ok, effect} = CRDT.downstream(type_module, {operation, argument}, current_app_view)
        message_to_broadcast = {key_all, effect, type_module}
        {app_view_updated, pending, delivered_updated, vc_new_incremented} = rco_broadcast_crdts(message_to_broadcast, state_all)
        {app_view_updated, pending, delivered_updated, vc_new_incremented}

      :reg_mv_ob ->
        type_module = Reg_MV_OB
        initial_value = :hello_mv_reg
        current_app_view = Map.get(app_view, key_all, CRDT.new(type_module, initial_value))
        {:ok, effect} = CRDT.downstream(type_module, {operation, argument}, current_app_view)
        # IO.puts("!!!reg_mv_ob effect: #{inspect(effect)}")
        message_to_broadcast = {key_all, effect, type_module}
        {app_view_updated, pending, delivered_updated, vc_new_incremented} = rco_broadcast_crdts(message_to_broadcast, state_all)
        {app_view_updated, pending, delivered_updated, vc_new_incremented}

      :tp_set_sb ->
        type_module = Tp_Set_SB
        current_app_view = Map.get(app_view, key_all, CRDT.new(type_module))
        {:ok, {added_result, deleted_result}} = CRDT.downstream(type_module, {operation, argument}, current_app_view)
        {:ok, _difference_state, {new_added_set, new_deleted_set}} = CRDT.update(type_module, {:update, {added_result, deleted_result}}, current_app_view)

        message_to_broadcast = {key_all, {new_added_set, new_deleted_set}, type_module} # Send both add and delete states because it is state-based CRDT.
        # Receiving servers will have same add and delete states
        {app_view_updated, pending, delivered_updated, vc_new_incremented} = rco_broadcast_crdts(message_to_broadcast, state_all)
        {app_view_updated, pending, delivered_updated, vc_new_incremented}

      :tp_set_expanded_sb ->
        type_module = Tp_Set_Expanded_SB
        current_app_view = Map.get(app_view, key_all, CRDT.new(type_module))
        {:ok, {added_result, deleted_result}} = CRDT.downstream(type_module, {operation, argument}, current_app_view)
        {:ok, _difference_state, {new_added_set, new_deleted_set}} = CRDT.update(type_module, {:update, {added_result, deleted_result}}, current_app_view)

        message_to_broadcast = {key_all, {new_added_set, new_deleted_set}, type_module} # Send both add and delete states because it is state-based CRDT.
        # Receiving servers will have same add and delete states
        {app_view_updated, pending, delivered_updated, vc_new_incremented} = rco_broadcast_crdts(message_to_broadcast, state_all)
        {app_view_updated, pending, delivered_updated, vc_new_incremented}

      :ew_flag_ob ->
        type_module = EW_Flag_OB
        state = Map.get(app_view, key_all, CRDT.new(type_module))
        {:ok, effect} = CRDT.downstream(type_module, {operation, argument}, state)

        message_to_broadcast = {key_all, effect, type_module} # operation-based CRDT. It is actually my way of implementing enable-wins. It could also be implemented as state-based.
        {app_view_updated, pending, delivered_updated, vc_new_incremented} = rco_broadcast_crdts(message_to_broadcast, state_all) # It returns these values because in that function it makes delivery to the upper layer.
        {app_view_updated, pending, delivered_updated, vc_new_incremented}

      :dw_flag_ob ->
        type_module = DW_Flag_OB
        state = Map.get(app_view, key_all, CRDT.new(type_module))
        {:ok, effect} = CRDT.downstream(type_module, {operation, argument}, state)

        message_to_broadcast = {key_all, effect, type_module} # operation-based CRDT. It could also be implemented as state-based.
        {app_view_updated, pending, delivered_updated, vc_new_incremented} = rco_broadcast_crdts(message_to_broadcast, state_all)
        {app_view_updated, pending, delivered_updated, vc_new_incremented}

      :lww_flag_ob ->
        type_module = LWW_Flag_OB
        current_app_view = Map.get(app_view, key_all, CRDT.new(type_module))
        {:ok, effect} = CRDT.downstream(type_module, {operation, argument}, current_app_view)

        message_to_broadcast = {key_all, effect, type_module} # operation-based CRDT.
        {app_view_updated, pending, delivered_updated, vc_new_incremented} = rco_broadcast_crdts(message_to_broadcast, state_all)
        {app_view_updated, pending, delivered_updated, vc_new_incremented}

      end
    {:reply, vc_new_incremented, {global_name, app_view_updated, pending, delivered_updated, vc_new_incremented}}

    else
      {:reply, vc, state_all}
    end
  end


  @spec rco_broadcast_crdts(any(), state :: {atom(), map(), map(), list(), map()}) :: {map(), map(), list(), map()}
  def rco_broadcast_crdts(m, {global_name,app_view, pending, delivered, vc}) do
    {vc_new, server_list} = Vectorclock.init_vector_clocks(vc)

    m_id = id_unique()
    message_with_m_id = [m_id, m]
    {app_view_updated, delivered_updated} = rco_deliver_crdts(m, m_id, delivered, app_view)
    rb_broadcast(vc_new, m, server_list, m_id, :rb_deliver_crdts)

    # taken from: https://hexdocs.pm/elixir/Map.html#update/4
    vc_new_incremented = Map.update(vc_new, node(), 1, fn existing_value -> existing_value + 1 end)

    {app_view_updated, pending, delivered_updated, vc_new_incremented}
  end

  # appended the message id before
  @spec rb_broadcast(map(), any(), list(), any(), atom()) :: :ok
  def rb_broadcast(vc, m, server_list, m_id, request_info) do
    message_with_m_id = [m_id, m]
    beb_broadcast(vc, message_with_m_id, server_list, request_info)
  end

  @spec beb_broadcast(map(), any(), list(), atom()) :: :ok
  def beb_broadcast(vc, m, server_list, request_info) do
    Enum.each(server_list, fn server_name ->
      GenServer.cast(:global.whereis_name(server_name), {request_info, {{self(), node()}, vc, m}})
    end)
  end

  @spec rco_deliver_crdts( m :: {any(), any(), module()},any(), list(), map()) :: {map(), list()}
  def rco_deliver_crdts(m, m_id, delivered, app_view) do
    {app_view_updated, delivered_updated} = if !Enum.member?(delivered, m_id) do
      {key, effect, type_module} = m

      app_view_updated = case type_module do
        Counter_PN_OB ->
          current_app_view = Map.get(app_view, key, CRDT.new(type_module))
          {:ok, new_state} = CRDT.update(type_module, effect, current_app_view)
          app_view_updated = Map.put(app_view, key, new_state)
          app_view_updated

        Set_AW_OB ->
          add_or_delete = elem(effect, 0)
          {add_set, delete_set} = Map.get(app_view, key, CRDT.new(type_module))

          app_view_updated =
            case add_or_delete do
              :add ->
                id = elem(effect, 1)
                element = elem(effect, 2)
                {:ok, _difference_state, new_add_set} = CRDT.update(type_module, effect, {add_set, delete_set})
                Map.put(app_view, key, {new_add_set, delete_set})

              :delete ->
                matching_elements = elem(effect, 1)
                {:ok, _difference_state, new_delete_set} = CRDT.update(type_module, effect, {add_set, delete_set})
                Map.put(app_view, key, {add_set, new_delete_set})
            end
          app_view_updated

        Tp_Set_SB ->
          {new_added_set, new_delete_set} = effect

          {old_add_set, old_delete_set} = Map.get(app_view, key, {MapSet.new(), MapSet.new()})

          merged_add_set = MapSet.union(old_add_set, new_added_set)
          merged_delete_set = MapSet.union(old_delete_set, new_delete_set)

          Map.put(app_view, key, {merged_add_set, merged_delete_set})

        Tp_Set_Expanded_SB ->
          {new_added_set, new_delete_set} = effect

          {old_add_set, old_delete_set} = Map.get(app_view, key, {MapSet.new(), MapSet.new()})

          merged_add_set = MapSet.union(old_add_set, new_added_set)
          merged_delete_set = MapSet.union(old_delete_set, new_delete_set)

          Map.put(app_view, key, {merged_add_set, merged_delete_set})

        Reg_MV_OB ->
          {merged_vc_current, register_value_with_last_vc_current} = Map.get(app_view, key, CRDT.new(type_module))
          # {%{ {"J", :reg_mv_ob, "V"} => {%{minidote_server1@localhost: 7}, [{%{minidote_server1@localhost: 7}, :hi_mv}]}}

          {:ok, {merged_vc_new, register_value_with_last_vc_new}} = CRDT.update(type_module, effect, {merged_vc_current, register_value_with_last_vc_current})
          Map.put(app_view, key, {merged_vc_new, register_value_with_last_vc_new})

        EW_Flag_OB ->
          current_state = Map.get(app_view, key, CRDT.new(type_module))
          {:ok, tokens} = CRDT.update(type_module, effect, current_state)
          Map.put(app_view, key, tokens)

        DW_Flag_OB ->
          current_state = Map.get(app_view, key, CRDT.new(type_module))
          {:ok, {enable_list,disable_list}} = CRDT.update(type_module, effect, current_state)
          IO.puts("Enable list server module: #{inspect(enable_list)}")
          IO.puts("Disable list server module: #{inspect(disable_list)}")
          Map.put(app_view, key, {enable_list,disable_list})

        LWW_Flag_OB ->
          current_state = Map.get(app_view, key, CRDT.new(type_module))
          {:ok, new_state} = CRDT.update(type_module, effect, current_state)
          Map.put(app_view, key, new_state)

      end

      delivered_updated = delivered ++ [m_id]
      {app_view_updated, delivered_updated}
    else
      {app_view, delivered}
    end
    {app_view_updated, delivered_updated}
  end

  @spec handle_cast(
  {:rb_deliver_crdts, {{pid() | atom(), atom()}, map(), [any()]}}, state :: {atom(), map(), map(), list(),map()}) :: {:noreply, {atom(), map(), map(), list(), map()}}
  @impl true
  def handle_cast({:rb_deliver_crdts, {{pk, node_name}, vcm, m_with_id}},{global_name, app_view, pending, delivered, vc}) do
    # init vector_clocks of each server if they have not initialized yet.
    {vc_initialized_fully, server_list} = Vectorclock.init_vector_clocks(vc)

    m_id = hd(m_with_id)
    m_only_message = hd(tl(m_with_id))

    pending_vc_delivered_appview_result =
      if(pk != self() and !Enum.member?(delivered, m_id)) do
        IO.puts("!!!!!!!!!!!!!!!WE ARE INSIDE!!!!!!!!!!!!!!!!")
        pending_new = Map.put_new(pending, pk, {vcm, m_only_message, m_id})
        pending_vc_delivered_appview_updated =
          Enum.map(
            pending_new,
            fn {q, {vcmq, mq, m_id}} ->
              if(Vectorclock.leq(vcmq, vc_initialized_fully)) do

                pending_new_deleted_one_element = Map.delete(pending_new, q)
                {app_view_updated, delivered_updated} = rco_deliver_crdts(mq, m_id, delivered, app_view)
                {:ok, server_list} = LinkLayer.all_nodes(:global.whereis_name(to_string(:link_layer_server) <> "_" <> to_string(node())))
                server_list_updated = Enum.filter(server_list, fn x -> !String.contains?(to_string(x), "link_layer_server") and String.contains?(to_string(x), "server") end)

                rb_broadcast(vc_initialized_fully, mq, server_list_updated, m_id, :rb_deliver_crdts) #RESEND TO ALL OTHER SERVERS.
                # taken from: https://hexdocs.pm/elixir/Map.html#update/4
                vc_new_incremented =
                  Map.update(vc_initialized_fully, node_name, 1, fn existing_value ->
                    existing_value + 1
                  end)

                # It creates [[pending_new_deleted_one_element, vc_new_incremented, delivered_updated]] idk know why.
                [pending_new_deleted_one_element, vc_new_incremented, delivered_updated, app_view_updated]
              end
            end
          )
        pending_vc_delivered_appview_updated
      end

    # Now seperate the list into two parts first element is pending map, second is vecto clock, third is delivered and forth is app_view.
    # Reason of the approach was having difficulties from the restrictions of Enum.map().
    {pending_final, vc_final, delivered_final, app_view_final} =
      if(pending_vc_delivered_appview_result != nil and is_list(pending_vc_delivered_appview_result) and hd(pending_vc_delivered_appview_result) != nil) do
        # to get rid of [[pending_new_deleted_one_element, vc_new_incremented]]
        pending_and_vc_result_no_shell_list = hd(pending_vc_delivered_appview_result)
        {hd(pending_and_vc_result_no_shell_list), hd(tl(pending_and_vc_result_no_shell_list)), hd(tl(tl(pending_and_vc_result_no_shell_list))), hd(tl(tl(tl(pending_and_vc_result_no_shell_list))))}
      else
        {pending, vc_initialized_fully, delivered, app_view}
      end

    IO.puts("Final: #{inspect(app_view_final)}")
    IO.puts("pending_final: #{inspect(pending_final)}")
    IO.puts("vc_final: #{inspect(vc_final)}")
    IO.puts("")

    {:noreply, {global_name,app_view_final, pending_final, delivered_final, vc_final}}
  end

  @impl true
  def handle_info(msg, state) do
    Logger.warning("Unhandled info message: #{inspect(msg)}")
    {:noreply, state}
  end
end
