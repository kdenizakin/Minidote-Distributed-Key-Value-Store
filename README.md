# Minidote Distributed Key-Value Store

This is a distributed key-value store inspired by Antidote and built around CRDT-based replication. It focuses on causal broadcast, eventual consistency, and dynamic membership between connected BEAM nodes.
I implemented this project during my CS masters studies as a final assignment for the `Programming Distributed Systems` lecture in RPTU Kaiserslautern-Landau. 

## Overview

The system is designed to keep replicated data consistent across multiple nodes while supporting concurrent updates. It combines a custom server layer, a link layer for node discovery, and several CRDT implementations that allow replicas to converge without centralized coordination.

The project is organized around four main parts:

- Minidote Server
- Link Layer
- Causal Broadcast Algorithm
- CRDT Implementations
- Dynamic Membership

## Features

- Causal broadcast between distributed server nodes
- Support for 8 CRDT types
- Key-value based object storage
- Dynamic node discovery and membership handling
- State synchronization for newly joined servers
- Vector clock tracking for message ordering and delivery

## Architecture

### Minidote Server

The Minidote Server is the core component of the system. It is responsible for joining nodes to the cluster, registering them globally, creating a Link Layer instance, and managing CRDT update and read operations.

It also implements the causal broadcast logic used to propagate updates across the system. When a server receives a broadcast message, it re-broadcasts that message to other servers. Message identifiers are used to avoid duplicate processing.

Each server stores CRDT objects as key-value pairs in its local state. Depending on the CRDT type, the server broadcasts either the full state or only the operation.

### Link Layer

The Link Layer is responsible for discovering available nodes in the cluster. It reads node names from `nodes.txt` and uses that information to establish connections between BEAM virtual machines.

After nodes connect, the system can retrieve globally registered nodes and use them for communication. In practice, this layer helps bootstrap connectivity before normal distributed operations continue.

### CRDTs

The project supports 8 CRDTs. They are:

| Filename | CRDT Type / Description |
| :--- | :--- |
| `behavior_reg_mv_ob.ex` | Multi-Value Register (MV) - Operation-based |
| `behavior_tp_set_expanded_sb.ex` | Two-Phase Set (TP-Set) - State-based |
| `behavior_tp_set_sb.ex` | Two-Phase Set (TP-Set) - State-based |
| `behaviour_counter_pn_ob.ex` | Positive-Negative Counter (PN) - Operation-based |
| `behaviour_flag_dw_ob.ex` | Disable-Wins Flag (DW) - Operation-based |
| `behaviour_flag_ew_ob.ex` | Enable-Wins Flag (EW) - Operation-based |
| `behaviour_last_writer_wins_flag_ob.ex` | Last-Writer-Wins Flag (LWW) - Operation-based |
| `behaviour_set_aw_ob.ex` | Add-Wins Set (AW) - Operation-based |

*Key: **ob** = Operation-based, **sb** = State-based.*

Each CRDT provides downstream operations such as add, delete, increment, decrement, enable, disable, or set. The `update()` logic applies these operations to server state, while the broadcast strategy depends on whether the CRDT is operation-based or state-based.

### Dynamic Membership

Dynamic membership is handled through a text file based approach. When a server starts, it writes its name to `nodes.txt`, and other nodes use that file to discover available peers.

When a new server joins, it requests state information from an existing server and adopts that state as its initial replica state. It also connects to other known nodes and updates its vector clock information accordingly.

The project originally included logic to remove terminated nodes from the file during `:nodedown` events. However, that part was considered error-prone, so the current approach mainly relies on newly joined nodes writing themselves to the file.

## Naming Requirement

Server node names must include the word `server`.

This is an important implementation detail. Several parts of the system assume that server names follow this convention, including vector clock handling, file-based membership logic, and broadcast-related behavior.

For example, a valid server name looks like this:

```bash
minidote_server1@127.0.0.1
```

If the node name does not include `server`, the system will not run correctly.

## Running the Project

Start server nodes with:

```bash
iex --name minidote_server1@127.0.0.1 -S mix
```

Start client nodes with:

```bash
iex --name minidote1@127.0.0.1 -S mix
```

Make sure the server naming rule is respected before testing distributed communication.

## Replication Model

The system uses causal broadcast to deliver updates between servers in a causally consistent way. Depending on the CRDT, replication happens either by sending operations or by sending full state.

This design allows replicas to eventually converge even when updates happen concurrently on different nodes.

## Example Operations

Typical interactions include:

- Updating CRDT objects with `Minidote.update_objects/2`
- Reading stored objects with `Minidote.read_objects/2`
- Testing counters, sets, registers, and flag CRDTs across multiple nodes

The current project also includes manual test sequences for PN-Counters, add-wins sets, two-phase sets, multi-value registers, enable-wins flags, disable-wins flags, and last-writer-wins flags.

## Demo

Demo video:

[Google Drive Demo Folder](https://drive.google.com/drive/folders/184svIHbMw68PRmMT8_28CAXgUHL-FigG?usp=drive_link)

## Notes

Some helper functions were adapted from external sources and then adjusted during implementation and debugging. The project documentation also references external material related to CRDTs, AntidoteDB, and last-writer-wins semantics.

## Acknowledgements

- Marc Shapiro, Nuno Preguiça, Carlos Baquero, Marek Zawirski (2011), *A comprehensive study of Convergent and Commutative Replicated Data Types*
- Sarah Lee (2025), *Last Writer Wins in Distributed Systems*
- AntidoteDB CRDT implementation references
