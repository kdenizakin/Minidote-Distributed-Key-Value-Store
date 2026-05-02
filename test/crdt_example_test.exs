defmodule CrdtTest do
  use ExUnit.Case

  test "simple local counter" do
    typ = Counter_PN_OB

    # this data type is opaque
    # don't pattern match against the raw crdt type!
    counter_crdt = CRDT.new(typ)

    # to get the value, use value/2
    counter_value = CRDT.value(typ, counter_crdt)
    ^counter_value = 0

    # prepare an update operation
    # here, increment the crdt by 9
    # operations of counter_pn include:
    # {increment, integer()}
    # {decrement, integer()}
    # you can see which operations are supported
    # in the corresponding file,
    # i.e. in antidote_crdt_counter_pn.erl
    # in the '-type op()' specification

    # first, we need to generate the downstream effect
    # for simple counters, the current state of the CRDT is not important
    # we can supply :ignore as the state
    {:ok, downstream} = CRDT.downstream(typ, {:increment, 9}, :ignore)
    # otherwise, we would need to use counter_crdt as defined above
    # {:ok, downstream} = CRDT.downstream(typ, {:increment, 9}, counter_crdt)

    # this downstream effect should be broadcasted to all nodes
    # we assume the downstream effect arrived locally
    # to generate a new value, we apply the downstream effect to the current state
    {:ok, counter_crdt} = CRDT.update(typ, downstream, counter_crdt) #local state!

    # we have overwritten the old state
    # to get the new value, use value again
    counter_value = CRDT.value(typ, counter_crdt)
    ^counter_value = 9

    IO.inspect(counter_value)
  end

  test "counter_pn_ob test" do
    (nodes = [dc1, dc2]) = [TestSetup.start_node(:"minidote_server1"), TestSetup.start_node(:"minidote_server2")]
    # debug messages:
    TestSetup.mock_link_layer(nodes, %{:debug => true})

    result_update = :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 42}], :ignore])
    IO.puts("update counter: #{inspect(result_update)}")

    result_update2 = :rpc.call(dc2, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 42}], :ignore]) # send to other server
    IO.puts("update counter: #{inspect(result_update2)}")
    :timer.sleep(200) # I added wait here because this update will be read from another server.

    result_read1 = :rpc.call(dc1, Minidote, :read_objects, [[{"K", :counter_pn_ob, "V"}], :ignore])
    IO.puts("read counter: #{inspect(result_read1)}")
    assert {:ok, [{{"K", :counter_pn_ob, "V"}, 84}], _vc} = result_read1

    result_read2 = :rpc.call(dc2, Minidote, :read_objects, [[{"K", :counter_pn_ob, "V"}], :ignore]) # read from other server
    IO.puts("read counter: #{inspect(result_read2)}")
    assert {:ok, [{{"K", :counter_pn_ob, "V"}, 84}], _vc} = result_read2

    :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :decrement, 84}], :ignore])

    :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 10}], :ignore])
    :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 10}], :ignore])
    :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 10}], :ignore])
    :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 10}], :ignore])
    :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 10}], :ignore])
    :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 10}], :ignore])
    :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 10}], :ignore])
    :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 10}], :ignore])
    :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 10}], :ignore])
    :rpc.call(dc1, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :increment, 10}], :ignore])
    :timer.sleep(200)

    result_read3 = :rpc.call(dc2, Minidote, :read_objects, [[{"K", :counter_pn_ob, "V"}], :ignore])
    IO.puts("read counter: #{inspect(result_read3)}")
    assert {:ok, [{{"K", :counter_pn_ob, "V"}, 100}], _vc} = result_read3

    :rpc.call(dc2, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :decrement, 10}], :ignore]) # server2 this time
    :rpc.call(dc2, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :decrement, 10}], :ignore])
    :rpc.call(dc2, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :decrement, 10}], :ignore])
    :rpc.call(dc2, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :decrement, 10}], :ignore])
    :rpc.call(dc2, Minidote, :update_objects, [[{{"K", :counter_pn_ob, "V"}, :decrement, 10}], :ignore])
    :timer.sleep(200)

    result_read4 = :rpc.call(dc1, Minidote, :read_objects, [[{"K", :counter_pn_ob, "V"}], :ignore]) # read from dc1
    IO.puts("read counter: #{inspect(result_read4)}")
    assert {:ok, [{{"K", :counter_pn_ob, "V"}, 50}], _vc} = result_read4

    [TestSetup.stop_node(dc1), TestSetup.stop_node(dc2)]

  end

  test "set_aw_ob test" do
    (nodes = [dc1, dc2]) = [TestSetup.start_node(:"minidote_server1"), TestSetup.start_node(:"minidote_server2")]
    # debug messages:
    TestSetup.mock_link_layer(nodes, %{:debug => true})

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K2", :set_aw_ob, "V"}, :add, "A"}], :ignore])
    result = :rpc.call(dc1, Minidote, :read_objects, [[{"K2", :set_aw_ob, "V"}], :ignore])
    IO.puts("read after adding A: #{inspect(result)}")
    testing_map_set = MapSet.new(["A"])
    {:ok, [{{"K2", :set_aw_ob, "V"}, testing_map_set_result}], _vc} = result
    assert MapSet.equal?(testing_map_set, testing_map_set_result)

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K2", :set_aw_ob, "V"}, :delete, "A"}], :ignore])
    result2 = :rpc.call(dc1, Minidote, :read_objects, [[{"K2", :set_aw_ob, "V"}], :ignore])
    IO.puts("read after deleting A: #{inspect(result2)}")
    testing_map_set2 = MapSet.new()
    {:ok, [{{"K2", :set_aw_ob, "V"}, testing_map_set_result2}], _vc} = result2
    assert MapSet.equal?(testing_map_set2, testing_map_set_result2)

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K2", :set_aw_ob, "V"}, :add, "H"}], :ignore])
    {:ok, vc} = :rpc.call(dc2, Minidote, :update_objects, [[{{"K2", :set_aw_ob, "V"}, :add, "E"}], :ignore]) # TRY OTHER SERVER
    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K2", :set_aw_ob, "V"}, :add, "L"}], :ignore])
    {:ok, vc} = :rpc.call(dc2, Minidote, :update_objects, [[{{"K2", :set_aw_ob, "V"}, :add, "L"}], :ignore]) # TRY OTHER SERVER
    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K2", :set_aw_ob, "V"}, :add, "O"}], :ignore])
    result3 = :rpc.call(dc1, Minidote, :read_objects, [[{"K2", :set_aw_ob, "V"}], :ignore])
    IO.puts("read after adding HELLO: #{inspect(result3)}")
    testing_map_set3 = MapSet.new(["H","E","L","L","O"])
    {:ok, [{{"K2", :set_aw_ob, "V"}, testing_map_set_result3}], _vc} = result3
    assert MapSet.equal?(testing_map_set3, testing_map_set_result3)

    [TestSetup.stop_node(dc1), TestSetup.stop_node(dc2)]

  end

  test "tp_set_sb test" do
    (nodes = [dc1, dc2]) = [TestSetup.start_node(:"minidote_server1"), TestSetup.start_node(:"minidote_server2")]

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K3", :tp_set_sb, "V"}, :add, "hello"}], :ignore])
    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K3", :tp_set_sb, "V"}, :delete, "hello"}], :ignore])
    result = :rpc.call(dc1, Minidote, :read_objects, [[{"K3", :tp_set_sb, "V"}], :ignore])

    testing_map_set = MapSet.new()
    {:ok, [{{"K3", :tp_set_sb, "V"}, testing_map_set_result}], _vc} = result
    assert MapSet.equal?(testing_map_set, testing_map_set_result)

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K3", :tp_set_sb, "V"}, :add, "hello"}], :ignore]) # trying to add same element which is not possible
    result2 = :rpc.call(dc1, Minidote, :read_objects, [[{"K3", :tp_set_sb, "V"}], :ignore])
    testing_map_set2 = MapSet.new()
    {:ok, [{{"K3", :tp_set_sb, "V"}, testing_map_set_result2}], _vc} = result2
    assert MapSet.equal?(testing_map_set2, testing_map_set_result2)

    [TestSetup.stop_node(dc1), TestSetup.stop_node(dc2)]
  end

  test "tp_set_expanded_sb test" do
    (nodes = [dc1, dc2]) = [TestSetup.start_node(:"minidote_server1"), TestSetup.start_node(:"minidote_server2")]

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K3.2", :tp_set_expanded_sb, "V"}, :add, "hello"}], :ignore])
    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K3.2", :tp_set_expanded_sb, "V"}, :delete, "hello"}], :ignore])
    result = :rpc.call(dc1, Minidote, :read_objects, [[{"K3.2", :tp_set_expanded_sb, "V"}], :ignore])

    testing_map_set = MapSet.new()
    {:ok, [{{"K3.2", :tp_set_expanded_sb, "V"}, testing_map_set_result}], _vc} = result
    assert MapSet.equal?(testing_map_set, testing_map_set_result)

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K3.2", :tp_set_expanded_sb, "V"}, :add, "hello"}], :ignore]) # trying to add same element which is possible now for expanded version.
    result2 = :rpc.call(dc1, Minidote, :read_objects, [[{"K3.2", :tp_set_expanded_sb, "V"}], :ignore])
    testing_map_set2 = MapSet.new(["hello"])
    {:ok, [{{"K3.2", :tp_set_expanded_sb, "V"}, testing_map_set_result2}], _vc} = result2
    assert MapSet.equal?(testing_map_set2, testing_map_set_result2)

    [TestSetup.stop_node(dc1), TestSetup.stop_node(dc2)]
  end

  test "reg_mv_ob test" do
    (nodes = [dc1, dc2]) = [TestSetup.start_node(:"minidote_server1"), TestSetup.start_node(:"minidote_server2")]

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K4", :reg_mv_ob, "V"}, :set, :hi_mv}], :ignore])
    result = :rpc.call(dc1, Minidote, :read_objects, [[{"K4", :reg_mv_ob, "V"}], :ignore])
    IO.puts("read hi_mv?: #{inspect(result)}")

    testing_list = [:hi_mv]
    {:ok, [{{"K4", :reg_mv_ob, "V"}, testing_result}], _vc} = result
    assert testing_list === testing_result

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K4", :reg_mv_ob, "V"}, :set, :roger_federer}], :ignore])
    :timer.sleep(200)
    result2 = :rpc.call(dc2, Minidote, :read_objects, [[{"K4", :reg_mv_ob, "V"}], :ignore])
    testing_list2 = [:roger_federer, :hello_world_multi_value] # for the first update it is natural to have concurrent operations with the init and a message.
    {:ok, [{{"K4", :reg_mv_ob, "V"}, testing_result2}], _vc} = result2
    assert testing_list2 === testing_result2

    {:ok, vc} = :rpc.call(dc2, Minidote, :update_objects, [[{{"K4", :reg_mv_ob, "V"}, :set, :rafael_nadal}], :ignore])
    :timer.sleep(200)
    result3 = :rpc.call(dc1, Minidote, :read_objects, [[{"K4", :reg_mv_ob, "V"}], :ignore])
    testing_list3 = [:rafael_nadal]
    {:ok, [{{"K4", :reg_mv_ob, "V"}, testing_result3}], _vc} = result3
    assert testing_list3 === testing_result3

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K4", :reg_mv_ob, "V"}, :set, :serena_williams}], :ignore])
    :timer.sleep(200)
    result4 = :rpc.call(dc2, Minidote, :read_objects, [[{"K4", :reg_mv_ob, "V"}], :ignore])
    testing_list4 = [:serena_williams]
    {:ok, [{{"K4", :reg_mv_ob, "V"}, testing_result4}], _vc} = result4
    assert testing_list4 === testing_result4

    [TestSetup.stop_node(dc1), TestSetup.stop_node(dc2)]

  end

  test "ew_flag_ob and dw_flag_ob test" do
    (nodes = [dc1, dc2]) = [TestSetup.start_node(:"minidote_server1"), TestSetup.start_node(:"minidote_server2")]

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K5", :ew_flag_ob, "V"}, :enable, nil}], :ignore])
    result = :rpc.call(dc1, Minidote, :read_objects, [[{"K5", :ew_flag_ob, "V"}], vc])
    {:ok, [{{"K5", :ew_flag_ob, "V"}, testing_result}], _vc} = result
    IO.puts("read enable wins: #{inspect(result)}")
    assert true == testing_result

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K5", :ew_flag_ob, "V"}, :disable, nil}], vc])
    result2 = :rpc.call(dc1, Minidote, :read_objects, [[{"K5", :ew_flag_ob, "V"}], vc])
    {:ok, [{{"K5", :ew_flag_ob, "V"}, testing_result2}], _vc} = result2
    IO.puts("read enable wins (disabled): #{inspect(result2)}")

    assert false == testing_result2


    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K6", :dw_flag_ob, "V"}, :enable, nil}], :ignore])
    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K6", :dw_flag_ob, "V"}, :disable, nil}], :ignore])
    result3 = :rpc.call(dc1, Minidote, :read_objects, [[{"K6", :dw_flag_ob, "V"}], :ignore])
    {:ok, [{{"K6", :dw_flag_ob, "V"}, testing_result3}], _vc} = result3
    IO.puts("read enable wins (reset): #{inspect(result3)}")
    assert false == testing_result3

    [TestSetup.stop_node(dc1), TestSetup.stop_node(dc2)]

  end

  test "lww_flag_ob" do
    (nodes = [dc1, dc2]) = [TestSetup.start_node(:"minidote_server1"), TestSetup.start_node(:"minidote_server2")]

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K7", :lww_flag_ob, "V"}, :enable, nil}], :ignore])
    result = :rpc.call(dc1, Minidote, :read_objects, [[{"K7", :lww_flag_ob, "V"}], :ignore])
     {:ok, [{{"K7", :lww_flag_ob, "V"}, testing_result}], _vc} = result
    IO.puts("read lww flag: #{inspect(result)}")
    assert true == testing_result

    {:ok, vc} = :rpc.call(dc1, Minidote, :update_objects, [[{{"K7", :lww_flag_ob, "V"}, :disable, nil}], :ignore])
    result2 = :rpc.call(dc1, Minidote, :read_objects, [[{"K7", :lww_flag_ob, "V"}], :ignore])
    {:ok, [{{"K7", :lww_flag_ob, "V"}, testing_result2}], _vc} = result2
    IO.puts("read lww flag: #{inspect(result2)}")
    assert false == testing_result2

    [TestSetup.stop_node(dc1), TestSetup.stop_node(dc2)]

  end



end
