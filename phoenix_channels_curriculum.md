# Phoenix Channels Mastery Curriculum
## Production-Grade Learning Path for Real-Time Systems

---

## 📚 PROJECT 1: Real-Time Team Chat Application
**Difficulty:** Foundation | **Duration:** 1-2 weeks

### Project Overview
Build a Slack-like team communication platform with multiple chat rooms, direct messaging, typing indicators, and online presence. This project establishes foundational channel concepts that underpin all real-time Phoenix applications.

**Why It Matters:** Chat is the "Hello World" of real-time systems. Every pattern you learn here—authentication, presence, broadcasting, message handling—applies to more complex scenarios. Most production systems use these exact patterns.

### Technical Requirements

**Phoenix Channel Features:**
- Socket authentication with Phoenix.Token
- Multiple channel types (RoomChannel, DirectMessageChannel)
- Presence tracking for online/offline status
- Broadcast messages to room subscribers
- Private direct message channels
- Typing indicators with temporary state
- Message read receipts

**Database Schema:**
```elixir
# users table
- id, email, username, password_hash, inserted_at, updated_at

# rooms table
- id, name, description, created_by_id, inserted_at, updated_at

# messages table
- id, content, user_id, room_id, inserted_at

# room_memberships table
- id, user_id, room_id, joined_at

# direct_messages table
- id, content, sender_id, recipient_id, read_at, inserted_at
```

**Performance Targets:**
- Support 1,000 concurrent users
- Message delivery latency < 100ms
- Handle 50 messages/second per room
- Presence updates < 50ms

### Architecture Design

**Channel Structure:**
```
MyAppWeb.Socket
├── "room:lobby" → RoomChannel
├── "room:*" → RoomChannel (e.g., "room:123")
├── "dm:user:*" → DirectMessageChannel (e.g., "dm:user:456")
└── "notifications:*" → NotificationChannel
```

**Topic Naming Convention:**
- Rooms: `"room:#{room_id}"` or `"room:lobby"`
- DMs: `"dm:user:#{user_id}"` (user's personal DM channel)
- Notifications: `"notifications:#{user_id}"`

**State Management:**
- No server-side state in channels (keep channels stateless)
- Use Presence for tracking online users
- Store messages in PostgreSQL
- Use ETS for rate limiting per user

**PubSub Strategy:**
- Local PubSub for single-node development
- Phoenix.PubSub.PG2 ready for multi-node (later)

### Implementation Phases

**Phase 1: Basic Channel Setup (Days 1-3)**
```elixir
# lib/my_app_web/channels/user_socket.ex
defmodule MyAppWeb.UserSocket do
  use Phoenix.Socket

  channel "room:*", MyAppWeb.RoomChannel
  channel "dm:user:*", MyAppWeb.DirectMessageChannel

  @impl true
  def connect(%{"token" => token}, socket, _connect_info) do
    case Phoenix.Token.verify(socket, "user socket", token, max_age: 86400) do
      {:ok, user_id} ->
        socket = assign(socket, :user_id, user_id)
        {:ok, socket}
      {:error, _reason} ->
        :error
    end
  end

  def connect(_params, _socket, _connect_info), do: :error

  @impl true
  def id(socket), do: "user_socket:#{socket.assigns.user_id}"
end

# lib/my_app_web/channels/room_channel.ex
defmodule MyAppWeb.RoomChannel do
  use MyAppWeb, :channel
  alias MyApp.Chat
  alias MyAppWeb.Presence

  @impl true
  def join("room:" <> room_id, _payload, socket) do
    if authorized?(socket, room_id) do
      send(self(), :after_join)
      {:ok, socket}
    else
      {:error, %{reason: "unauthorized"}}
    end
  end

  @impl true
  def handle_info(:after_join, socket) do
    {:ok, _} = Presence.track(socket, socket.assigns.user_id, %{
      online_at: inspect(System.system_time(:second))
    })
    
    push(socket, "presence_state", Presence.list(socket))
    {:noreply, socket}
  end

  # Handle incoming messages
  @impl true
  def handle_in("new_msg", %{"body" => body}, socket) do
    "room:" <> room_id = socket.topic
    
    case Chat.create_message(%{
      content: body,
      user_id: socket.assigns.user_id,
      room_id: room_id
    }) do
      {:ok, message} ->
        broadcast!(socket, "new_msg", %{
          id: message.id,
          body: message.content,
          user_id: message.user_id,
          inserted_at: message.inserted_at
        })
        {:reply, {:ok, %{id: message.id}}, socket}
      
      {:error, changeset} ->
        {:reply, {:error, %{errors: changeset}}, socket}
    end
  end

  def handle_in("typing", _payload, socket) do
    broadcast_from!(socket, "user_typing", %{
      user_id: socket.assigns.user_id
    })
    {:noreply, socket}
  end

  defp authorized?(socket, room_id) do
    Chat.user_can_access_room?(socket.assigns.user_id, room_id)
  end
end
```

**Client-side Setup:**
```javascript
// assets/js/socket.js
import {Socket, Presence} from "phoenix"

let socket = new Socket("/socket", {
  params: {token: window.userToken},
  logger: (kind, msg, data) => { console.log(`${kind}: ${msg}`, data) }
})

socket.connect()

let channel = socket.channel("room:lobby", {})
let presence = new Presence(channel)

presence.onSync(() => {
  displayUsers(presence.list())
})

channel.on("new_msg", payload => {
  renderMessage(payload)
})

channel.on("user_typing", payload => {
  showTypingIndicator(payload.user_id)
})

channel.join()
  .receive("ok", resp => { console.log("Joined successfully", resp) })
  .receive("error", resp => { console.log("Unable to join", resp) })

// Send message
document.querySelector("#message-form").addEventListener("submit", (e) => {
  e.preventDefault()
  let input = e.target.querySelector("#message-input")
  
  channel.push("new_msg", {body: input.value})
    .receive("ok", (msg) => console.log("Message sent", msg))
    .receive("error", (reasons) => console.log("Send failed", reasons))
  
  input.value = ""
})

// Typing indicator
let typingTimer
document.querySelector("#message-input").addEventListener("keypress", () => {
  clearTimeout(typingTimer)
  channel.push("typing", {})
  typingTimer = setTimeout(() => {}, 1000)
})
```

**Phase 2: Core Functionality (Days 4-7)**
- Implement direct messaging
- Add message persistence and history loading
- Build presence tracking with "last seen"
- Create typing indicators with debouncing
- Add basic message validation and sanitization

**Phase 3: Advanced Features (Days 8-11)**
- Message read receipts
- File upload support
- Message reactions (emoji)
- Search functionality
- Message editing and deletion
- User mentions (@username)

**Phase 4: Testing & Hardening (Days 12-14)**
- Unit tests for channel callbacks
- Integration tests for full message flow
- Test presence synchronization
- Load testing with 1000 concurrent users
- Error recovery testing

### Key Learning Outcomes

1. **Socket Authentication**: How to securely authenticate WebSocket connections using Phoenix.Token
2. **Channel Lifecycle**: Understanding join, handle_in, handle_info, terminate callbacks
3. **Broadcasting Patterns**: When to use broadcast!, broadcast_from!, vs push
4. **Presence Tracking**: Real-time user state management without database queries
5. **Topic Design**: Creating scalable topic naming conventions
6. **Client Integration**: Connecting JavaScript clients to Phoenix Channels
7. **State Management**: Why keeping channels stateless is crucial
8. **Message Ordering**: Understanding BEAM's message ordering guarantees

### Common Pitfalls

**1. Storing State in Channel Process**
```elixir
# ❌ BAD: State lost on channel crash
def handle_in("new_msg", msg, socket) do
  state = socket.assigns.messages ++ [msg]  # Don't do this!
  {:noreply, assign(socket, :messages, state)}
end

# ✅ GOOD: Persist to database
def handle_in("new_msg", msg, socket) do
  {:ok, message} = Chat.create_message(msg)
  broadcast!(socket, "new_msg", message)
  {:noreply, socket}
end
```

**2. Not Validating User Authorization on Join**
```elixir
# ❌ BAD: Anyone can join any room
def join("room:" <> _room_id, _payload, socket) do
  {:ok, socket}
end

# ✅ GOOD: Verify permissions
def join("room:" <> room_id, _payload, socket) do
  if Chat.can_access?(socket.assigns.user_id, room_id) do
    {:ok, socket}
  else
    {:error, %{reason: "unauthorized"}}
  end
end
```

**3. Broadcasting Too Frequently**
- Problem: Typing indicators sent on every keystroke
- Solution: Debounce on client-side, send max once per second

**4. Not Handling Disconnections**
- Problem: Client doesn't reconnect automatically
- Solution: Use Phoenix.Socket's built-in reconnection with exponential backoff

**5. Memory Leaks from Presence**
- Problem: Dead processes tracked in Presence
- Solution: Presence automatically cleans up, but ensure proper process termination

### Testing Strategy

**Unit Tests (channel_test.exs):**
```elixir
defmodule MyAppWeb.RoomChannelTest do
  use MyAppWeb.ChannelCase
  
  setup do
    user = insert(:user)
    room = insert(:room)
    
    {:ok, _, socket} =
      MyAppWeb.UserSocket
      |> socket("user_id", %{user_id: user.id})
      |> subscribe_and_join(MyAppWeb.RoomChannel, "room:#{room.id}")
    
    %{socket: socket, user: user, room: room}
  end
  
  test "new_msg broadcasts to all subscribers", %{socket: socket} do
    push(socket, "new_msg", %{"body" => "Hello"})
    assert_broadcast "new_msg", %{body: "Hello"}
  end
  
  test "joining without permission returns error" do
    user = insert(:user)
    room = insert(:private_room)
    
    {:ok, socket} = connect(MyAppWeb.UserSocket, %{user_id: user.id})
    
    assert {:error, %{reason: "unauthorized"}} = 
      subscribe_and_join(socket, MyAppWeb.RoomChannel, "room:#{room.id}")
  end
end
```

**Integration Tests:**
```elixir
test "full message flow from send to receive" do
  # Setup two users
  {:ok, user1_socket} = connect_user(user1)
  {:ok, user2_socket} = connect_user(user2)
  
  # Both join same room
  {:ok, _, socket1} = join(user1_socket, "room:lobby")
  {:ok, _, socket2} = join(user2_socket, "room:lobby")
  
  # User 1 sends message
  ref = push(socket1, "new_msg", %{"body" => "Hi"})
  assert_reply ref, :ok
  
  # User 2 receives it
  assert_push "new_msg", %{body: "Hi"}
end
```

**Load Testing (using k6 or similar):**
```javascript
// loadtest.js - simulate 1000 concurrent users
import ws from 'k6/ws';
import { check } from 'k6';

export let options = {
  vus: 1000,
  duration: '5m',
};

export default function () {
  const url = 'ws://localhost:4000/socket/websocket?token=xyz';
  
  ws.connect(url, function (socket) {
    socket.on('open', () => {
      socket.send(JSON.stringify({
        topic: 'room:lobby',
        event: 'phx_join',
        payload: {},
        ref: 1
      }));
    });
    
    socket.on('message', (data) => {
      check(data, { 'message received': (m) => m !== '' });
    });
    
    socket.setTimeout(() => {
      socket.send(JSON.stringify({
        topic: 'room:lobby',
        event: 'new_msg',
        payload: { body: 'Load test message' },
        ref: 2
      }));
    }, 1000);
  });
}
```

### Production Considerations

**Monitoring:**
```elixir
# Custom telemetry for channel metrics
:telemetry.execute(
  [:my_app, :channel, :message],
  %{count: 1, latency: latency},
  %{channel: "room", event: "new_msg"}
)

# Track in AppSignal/NewRelic/Datadog
defmodule MyAppWeb.Telemetry do
  def handle_event([:my_app, :channel, :message], measurements, metadata, _config) do
    # Send to monitoring service
    Metrics.increment("channel.messages", 
      tags: [channel: metadata.channel])
  end
end
```

**Security Best Practices:**
1. Always validate tokens on socket connect
2. Re-authorize on channel join (token might be valid but user lost access)
3. Sanitize all user input before broadcasting
4. Rate limit messages per user (10 msg/sec max)
5. Use HTTPS/WSS in production
6. Implement CSRF protection for token generation

**Performance Optimization:**
```elixir
# Use :via tuple for named channels to avoid atom exhaustion
def handle_info({:broadcast, event, payload}, socket) do
  push(socket, event, payload)
  {:noreply, socket}
end

# Batch presence updates
def handle_info(:flush_presence, socket) do
  updates = get_and_clear_presence_buffer()
  Enum.each(updates, fn update ->
    broadcast(socket, "presence_diff", update)
  end)
  {:noreply, socket}
end
```

**Scaling Strategy:**
- Single node can handle 10K-100K connections
- Use libcluster for multi-node clustering when needed
- PubSub automatically syncs across nodes
- Monitor channel process count: `length(DynamicSupervisor.which_children(MyApp.ChannelSupervisor))`

### Extension Ideas

1. **Message Threading**: Reddit-style comment threads
2. **Voice/Video Signaling**: WebRTC signaling over channels
3. **Bot Integration**: Slash commands and automated responses
4. **Message Translation**: Auto-translate messages to user's language
5. **Analytics Dashboard**: Real-time message statistics
6. **Moderation Tools**: Message flagging, user banning
7. **Channel History**: Infinite scroll message loading
8. **Push Notifications**: Notify offline users via FCM/APNS

### Real-World Application

**Production Systems Using This Pattern:**
- **Discord**: Massive-scale chat with millions of concurrent users
- **Slack**: Team communication with presence and typing indicators
- **WhatsApp Web**: Real-time message synchronization
- **GitHub**: Live comment updates on issues/PRs
- **Figma**: Real-time cursor positions in this same channel pattern

**Key Insight:** This pattern is so fundamental that Phoenix Channels itself was extracted from this exact use case. Every advanced real-time feature builds on these core concepts.

---

## 📚 PROJECT 2: Collaborative Code Editor
**Difficulty:** Intermediate | **Duration:** 2-3 weeks

### Project Overview
Build a Google Docs-style collaborative code editor where multiple users can edit the same document simultaneously with operational transformation for conflict resolution, live cursor positions, and user presence.

**Why It Matters:** Teaches conflict resolution in distributed systems, operational transformation algorithms, fine-grained state synchronization, and handling high-frequency updates—critical skills for any real-time collaborative application.

### Technical Requirements

**Phoenix Channel Features:**
- High-frequency operation broadcasts (100+ ops/second)
- Operational Transformation (OT) or CRDT for conflict resolution
- Cursor position tracking
- Document locking and permissions
- Change history and undo/redo
- Intercept outgoing broadcasts for OT application

**Database Schema:**
```elixir
# documents table
- id, title, content, owner_id, version, inserted_at, updated_at

# operations table
- id, document_id, user_id, operation_type, position, content, version, inserted_at

# document_collaborators table
- id, document_id, user_id, permission_level, joined_at

# cursors table (ETS - in memory)
- document_id, user_id, line, column, last_updated
```

**Performance Targets:**
- Support 50 concurrent editors per document
- Operation latency < 50ms
- Handle 200 operations/second per document
- No lost operations or conflicts
- Cursor updates < 30ms

### Architecture Design

**Channel Structure:**
```
"document:*" → DocumentChannel
  ├── handle_in("operation") → Apply OT and broadcast
  ├── handle_in("cursor") → Broadcast cursor position
  └── handle_info(:sync_state) → Periodic state synchronization
```

**GenServer for Document State:**
```elixir
# Holds authoritative document state
defmodule MyApp.DocumentServer do
  use GenServer
  
  # State: %{
  #   content: "document text",
  #   version: 42,
  #   operations: [],
  #   collaborators: MapSet
  # }
  
  def apply_operation(doc_id, operation) do
    GenServer.call(via(doc_id), {:apply_op, operation})
  end
  
  defp via(doc_id) do
    {:via, Registry, {MyApp.Registry, {:document, doc_id}}}
  end
end
```

**PubSub Strategy:**
- Document-specific topics: `"document:#{doc_id}"`
- High-frequency cursor updates: separate topic `"cursors:#{doc_id}"`
- Presence for active collaborators
- Multi-node: DynamicSupervisor with Horde for distributed document servers

### Implementation Phases

**Phase 1: Basic Real-Time Editing (Days 1-5)**
```elixir
defmodule MyAppWeb.DocumentChannel do
  use MyAppWeb, :channel
  alias MyApp.Documents
  
  def join("document:" <> doc_id, _params, socket) do
    if authorized?(socket, doc_id) do
      # Start document server if not running
      Documents.ensure_server_started(doc_id)
      
      # Get current document state
      {:ok, state} = Documents.get_state(doc_id)
      
      socket = assign(socket, :doc_id, doc_id)
      send(self(), :after_join)
      
      {:ok, %{content: state.content, version: state.version}, socket}
    else
      {:error, %{reason: "unauthorized"}}
    end
  end
  
  def handle_info(:after_join, socket) do
    Presence.track(socket, socket.assigns.user_id, %{
      color: random_color(),
      username: get_username(socket.assigns.user_id)
    })
    {:noreply, socket}
  end
  
  def handle_in("operation", %{"op" => op_data}, socket) do
    doc_id = socket.assigns.doc_id
    
    # Transform operation against concurrent operations
    case Documents.apply_operation(doc_id, %{
      type: op_data["type"],
      position: op_data["position"],
      content: op_data["content"],
      version: op_data["version"],
      user_id: socket.assigns.user_id
    }) do
      {:ok, transformed_op} ->
        # Broadcast to all except sender
        broadcast_from!(socket, "operation", transformed_op)
        {:reply, {:ok, %{version: transformed_op.version}}, socket}
      
      {:error, :version_mismatch} ->
        # Client needs to sync
        {:reply, {:error, %{reason: "version_mismatch"}}, socket}
    end
  end
  
  def handle_in("cursor", %{"line" => line, "column" => col}, socket) do
    broadcast_from!(socket, "cursor", %{
      user_id: socket.assigns.user_id,
      line: line,
      column: col
    })
    {:noreply, socket}
  end
end
```

**Client-Side OT Implementation:**
```javascript
// Simple insert/delete OT
class OperationalTransform {
  constructor(socket, docId) {
    this.socket = socket
    this.docId = docId
    this.version = 0
    this.pendingOps = []
    this.editor = null
  }
  
  initialize(editor, initialContent, version) {
    this.editor = editor
    this.version = version
    editor.setValue(initialContent)
    
    // Local changes
    editor.on('change', (instance, changeObj) => {
      if (changeObj.origin === 'remote') return
      
      const op = this.changeToOp(changeObj)
      this.sendOperation(op)
    })
    
    // Remote operations
    this.socket.on('operation', (op) => {
      this.applyRemoteOp(op)
    })
  }
  
  sendOperation(op) {
    this.pendingOps.push(op)
    
    this.socket.push('operation', {
      op: {
        type: op.type,
        position: op.position,
        content: op.content,
        version: this.version
      }
    })
    .receive('ok', (resp) => {
      this.version = resp.version
      this.pendingOps.shift()
    })
    .receive('error', (err) => {
      if (err.reason === 'version_mismatch') {
        this.requestSync()
      }
    })
  }
  
  applyRemoteOp(op) {
    // Transform against pending operations
    let transformedOp = op
    this.pendingOps.forEach(pending => {
      transformedOp = this.transform(transformedOp, pending)
    })
    
    // Apply to editor
    this.editor.replaceRange(
      transformedOp.content,
      this.editor.posFromIndex(transformedOp.position),
      null,
      'remote'
    )
    
    this.version = op.version
  }
  
  transform(op1, op2) {
    // Simplified OT transformation
    if (op1.position < op2.position) {
      return op1
    } else if (op1.position > op2.position) {
      return {
        ...op1,
        position: op1.position + op2.content.length
      }
    } else {
      // Concurrent edits at same position - server wins
      return op1
    }
  }
}
```

**Phase 2: Operational Transformation (Days 6-10)**
- Implement full OT algorithm (transform functions for insert/delete)
- Handle concurrent operations correctly
- Version vector for causality tracking
- Server-side operation history buffer

**Phase 3: Advanced Collaboration (Days 11-16)**
- Live cursor positions with user colors
- Selection ranges
- Code syntax highlighting synchronization
- Comment threads on specific lines
- User permissions (view-only, editor, admin)
- Document locking for exclusive editing

**Phase 4: Testing & Production (Days 17-21)**
- Fuzz testing for OT convergence
- Conflict resolution test scenarios
- Network partition simulation
- Load testing with 50 concurrent editors
- Recovery from server crashes

### Key Learning Outcomes

1. **Operational Transformation**: Understanding and implementing conflict-free replicated data types
2. **High-Frequency Updates**: Handling 100+ messages/second efficiently
3. **Stateful GenServers**: When and how to maintain server-side state
4. **Channel Interceptors**: Transforming outgoing messages
5. **Distributed State**: Keeping state consistent across nodes
6. **Version Vectors**: Tracking causality in distributed systems
7. **Throttling Strategies**: Debouncing cursor updates on client
8. **Recovery Patterns**: Syncing state after disconnection

### Common Pitfalls

**1. Not Transforming Operations**
- Problem: Concurrent edits cause document corruption
- Solution: Implement proper OT transformation functions

**2. Losing Operations During High Load**
- Problem: Operations dropped under heavy traffic
- Solution: Client-side retry with exponential backoff

**3. Memory Leaks from Operation History**
- Problem: Storing all operations forever
- Solution: Implement sliding window, persist to DB, clean old ops

**4. Cursor Update Storms**
- Problem: 50 users × 10 updates/sec = 500 msgs/sec
- Solution: Throttle cursor broadcasts to max 5/sec per user

**5. Race Conditions in DocumentServer**
- Problem: Concurrent operations arrive out of order
- Solution: Use version numbers and queue operations

### Testing Strategy

**OT Convergence Test:**
```elixir
defmodule MyApp.OTTest do
  use ExUnit.Case
  
  test "concurrent inserts converge to same state" do
    doc1 = "hello"
    doc2 = "hello"
    
    # User 1 inserts at position 5
    op1 = %{type: :insert, pos: 5, content: " world"}
    
    # User 2 inserts at position 0 (concurrent)
    op2 = %{type: :insert, pos: 0, content: "well "}
    
    # Apply ops in different orders
    result1 = doc1 |> apply_op(op1) |> apply_op(transform(op2, op1))
    result2 = doc2 |> apply_op(op2) |> apply_op(transform(op1, op2))
    
    assert result1 == result2  # Must converge!
    assert result1 == "well hello world"
  end
end
```

**Load Test:**
```elixir
# Simulate 50 concurrent editors
test "handles 50 concurrent editors" do
  doc_id = create_test_document()
  
  # Spawn 50 processes as editors
  tasks = for i <- 1..50 do
    Task.async(fn ->
      {:ok, socket} = connect_and_join(doc_id, user: i)
      
      # Each user makes 100 edits
      for _ <- 1..100 do
        push(socket, "operation", %{
          type: "insert",
          position: :rand.uniform(1000),
          content: "x"
        })
        
        :timer.sleep(10)  # 10ms between ops
      end
    end)
  end
  
  Task.await_many(tasks, 30_000)
  
  # Verify document integrity
  {:ok, final} = Documents.get_content(doc_id)
  assert String.length(final) == 5000  # 50 users × 100 ops
end
```

### Production Considerations

**Monitoring:**
- Track operation rate per document
- Monitor DocumentServer memory usage
- Alert on transformation errors
- Track average operation latency

**Scaling:**
```elixir
# Use Horde for distributed document servers
defmodule MyApp.DocumentSupervisor do
  use Horde.DynamicSupervisor
  
  def start_link(_) do
    Horde.DynamicSupervisor.start_link(__MODULE__, [], 
      name: __MODULE__)
  end
  
  def start_document(doc_id) do
    spec = {MyApp.DocumentServer, doc_id}
    Horde.DynamicSupervisor.start_child(__MODULE__, spec)
  end
end
```

**Performance Optimizations:**
1. Batch operations if possible (apply 10 at once)
2. Use binary diffing for large content changes
3. Compress operation history
4. Delta sync instead of full document on reconnect
5. Use ETS for cursor positions (ephemeral)

### Extension Ideas

1. **Rich Text Formatting**: Bold, italic, links with OT
2. **Code Execution**: Run code in editor (sandboxed)
3. **Version History**: Git-like commit history
4. **Branching**: Fork documents
5. **AI Assistance**: Code completion via channels
6. **Pair Programming**: Video chat + shared editor
7. **Code Review**: Inline comments and suggestions

### Real-World Application

- **Google Docs**: Operational transformation at massive scale
- **Figma**: Real-time design collaboration
- **VS Code Live Share**: Collaborative coding
- **Notion**: Real-time collaborative documents
- **Overleaf**: LaTeX document collaboration

---

## 📚 PROJECT 3: Real-Time Analytics Dashboard
**Difficulty:** Intermediate | **Duration:** 2 weeks

### Project Overview
Build a live analytics dashboard that streams metrics, events, and KPIs in real-time. Think Datadog or Grafana—charts update instantly as data arrives, with historical playback, alerts, and multi-metric correlation.

**Why It Matters:** Teaches data streaming patterns, time-series handling, efficient broadcasting for high-throughput scenarios, and real-time data aggregation—essential for monitoring systems, IoT, financial trading platforms.

### Technical Requirements

**Phoenix Channel Features:**
- Streaming time-series data (1000+ events/second)
- Client-side data aggregation
- Historical data playback at different speeds
- Multi-metric subscriptions (topic filtering)
- Alert notifications via channels
- Backpressure handling

**Database Schema:**
```elixir
# metrics table
- id, metric_name, value, tags (jsonb), timestamp

# dashboards table
- id, name, user_id, config (jsonb), inserted_at

# alerts table
- id, metric_name, condition, threshold, notified_at
```

**External Integrations:**
- StatsD/Prometheus for metric ingestion
- TimescaleDB for time-series storage
- Optional: Elasticsearch for metric search

**Performance Targets:**
- Ingest 10,000 metrics/second
- Broadcast to 100 concurrent dashboard viewers
- Query response < 200ms
- 99.9% metric delivery

### Architecture Design

**Channel Structure:**
```
"metrics:*" → MetricsChannel
  ├── "metrics:cpu" → CPU metrics only
  ├── "metrics:memory" → Memory metrics
  └── "metrics:all" → All metrics

"dashboard:*" → DashboardChannel
  ├── handle_in("subscribe_metrics") → Add topics
  └── handle_in("query_range") → Historical data
```

**GenServer for Metric Aggregation:**
```elixir
defmodule MyApp.MetricAggregator do
  use GenServer
  
  # Buffers metrics, aggregates, broadcasts every 1 second
  # Prevents overwhelming clients with individual events
  
  def start_link(_) do
    GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  end
  
  def init(_) do
    schedule_flush()
    {:ok, %{buffer: %{}, subscribers: MapSet.new()}}
  end
  
  def record_metric(name, value, tags \\ %{}) do
    GenServer.cast(__MODULE__, {:metric, name, value, tags})
  end
  
  def handle_cast({:metric, name, value, tags}, state) do
    # Buffer metric
    key = {name, tags}
    buffer = Map.update(state.buffer, key, [value], &[value | &1])
    {:noreply, %{state | buffer: buffer}}
  end
  
  def handle_info(:flush, state) do
    # Aggregate and broadcast
    Enum.each(state.buffer, fn {{name, tags}, values} ->
      aggregated = %{
        metric: name,
        avg: Enum.sum(values) / length(values),
        min: Enum.min(values),
        max: Enum.max(values),
        count: length(values),
        tags: tags,
        timestamp: System.system_time(:millisecond)
      }
      
      Phoenix.PubSub.broadcast(
        MyApp.PubSub,
        "metrics:#{name}",
        {:metric_update, aggregated}
      )
      
      Phoenix.PubSub.broadcast(
        MyApp.PubSub,
        "metrics:all",
        {:metric_update, aggregated}
      )
    end)
    
    schedule_flush()
    {:noreply, %{state | buffer: %{}}}
  end
  
  defp schedule_flush do
    Process.send_after(self(), :flush, 1_000)
  end
end
```

**Implementation Phases:**

**Phase 1: Basic Metric Streaming (Days 1-4)**
```elixir
defmodule MyAppWeb.MetricsChannel do
  use MyAppWeb, :channel
  
  def join("metrics:" <> metric_name, _params, socket) do
    if authorized?(socket) do
      # Subscribe to PubSub topic
      Phoenix.PubSub.subscribe(MyApp.PubSub, "metrics:#{metric_name}")
      
      # Send recent history
      recent = MyApp.Metrics.get_recent(metric_name, minutes: 5)
      
      {:ok, %{recent: recent}, assign(socket, :metric, metric_name)}
    else
      {:error, %{reason: "unauthorized"}}
    end
  end
  
  # Forward PubSub messages to channel
  def handle_info({:metric_update, data}, socket) do
    push(socket, "metric_update", data)
    {:noreply, socket}
  end
  
  def handle_in("query_range", %{"start" => start_ts, "end" => end_ts}, socket) do
    metric = socket.assigns.metric
    
    data = MyApp.Metrics.query_range(metric, start_ts, end_ts)
    
    {:reply, {:ok, %{data: data}}, socket}
  end
end
```

**Client-Side Dashboard:**
```javascript
import Chart from 'chart.js/auto'

class DashboardClient {
  constructor(socket, dashboardId) {
    this.socket = socket
    this.charts = new Map()
    this.channels = new Map()
  }
  
  subscribeMetric(metricName, chartConfig) {
    const channel = this.socket.channel(`metrics:${metricName}`, {})
    
    channel.on("metric_update", (data) => {
      this.updateChart(metricName, data)
    })
    
    channel.join()
      .receive("ok", (resp) => {
        // Initialize chart with recent data
        this.createChart(metricName, chartConfig, resp.recent)
      })
      .receive("error", (resp) => {
        console.error("Failed to subscribe:", resp)
      })
    
    this.channels.set(metricName, channel)
  }
  
  createChart(metricName, config, initialData) {
    const ctx = document.getElementById(`chart-${metricName}`)
    
    const chart = new Chart(ctx, {
      type: 'line',
      data: {
        labels: initialData.map(d => new Date(d.timestamp)),
        datasets: [{
          label: metricName,
          data: initialData.map(d => d.avg),
          borderColor: config.color,
          tension: 0.1
        }]
      },
      options: {
        responsive: true,
        scales: {
          x: { type: 'time' },
          y: { beginAtZero: true }
        },
        plugins: {
          streaming: {
            duration: 60000,  // 1 minute visible
            refresh: 1000,     // Update every second
            delay: 1000
          }
        }
      }
    })
    
    this.charts.set(metricName, chart)
  }
  
  updateChart(metricName, data) {
    const chart = this.charts.get(metricName)
    if (!chart) return
    
    // Add new data point
    chart.data.labels.push(new Date(data.timestamp))
    chart.data.datasets[0].data.push(data.avg)
    
    // Keep only last 60 points (1 minute at 1Hz)
    if (chart.data.labels.length > 60) {
      chart.data.labels.shift()
      chart.data.datasets[0].data.shift()
    }
    
    chart.update('none')  // No animation for real-time
  }
  
  // Historical playback
  playbackRange(metricName, startTs, endTs, speedMultiplier = 1) {
    const channel = this.channels.get(metricName)
    
    channel.push("query_range", {start: startTs, end: endTs})
      .receive("ok", (resp) => {
        this.animateData(metricName, resp.data, speedMultiplier)
      })
  }
  
  animateData(metricName, data, speed) {
    const chart = this.charts.get(metricName)
    let index = 0
    
    const interval = setInterval(() => {
      if (index >= data.length) {
        clearInterval(interval)
        return
      }
      
      const point = data[index]
      chart.data.labels.push(new Date(point.timestamp))
      chart.data.datasets[0].data.push(point.avg)
      chart.update('none')
      
      index++
    }, 1000 / speed)  // Faster playback
  }
}

// Usage
const socket = new Socket("/socket", {params: {token: userToken}})
socket.connect()

const dashboard = new DashboardClient(socket, "dashboard-1")
dashboard.subscribeMetric("cpu_usage", {color: "rgb(75, 192, 192)"})
dashboard.subscribeMetric("memory_usage", {color: "rgb(255, 99, 132)"})

// Play back last hour at 10x speed
dashboard.playbackRange("cpu_usage", Date.now() - 3600000, Date.now(), 10)
```

**Phase 2: Multi-Metric Correlation (Days 5-8)**
- Subscribe to multiple metrics simultaneously
- Cross-metric calculations (CPU vs Response Time correlation)
- Metric filtering by tags
- Dashboard layouts and configurations

**Phase 3: Alerts & Notifications (Days 9-11)**
- Real-time threshold alerts
- Alert rules engine
- Notification channels
- Alert history and acknowledgments

**Phase 4: Performance & Testing (Days 12-14)**
- Load testing with 10K metrics/second
- Backpressure handling
- Client-side data decimation (show every Nth point)
- Connection quality monitoring

### Key Learning Outcomes

1. **High-Throughput Broadcasting**: Handling thousands of events per second
2. **Data Aggregation**: Server-side buffering and aggregation patterns
3. **Time-Series Handling**: Efficient storage and querying of temporal data
4. **Backpressure Management**: Preventing client overload
5. **Selective Subscriptions**: Topic filtering and routing
6. **Historical Queries**: Mixing real-time and historical data
7. **Client-Side Optimization**: Efficient chart updates without re-rendering

### Common Pitfalls

**1. Broadcasting Every Single Event**
- Problem: 10K events/sec overwhelms clients
- Solution: Aggregate server-side, broadcast at human-perceivable rate (1-10Hz)

**2. Not Handling Slow Clients**
- Problem: One slow client blocks broadcasts to others
- Solution: Use `broadcast_from!` and let slow clients catch up

**3. Memory Leaks from Unbounded Buffers**
- Problem: Metric buffer grows indefinitely
- Solution: Fixed-size ring buffer, flush periodically

**4. Chart Performance Degradation**
- Problem: Too many data points slow down browser
- Solution: Decimate data (show every 10th point), use canvas-based charts

### Testing Strategy

```elixir
# Load test metric ingestion
test "handles 10K metrics per second" do
  # Generate high-frequency metrics
  task = Task.async(fn ->
    for _ <- 1..10_000 do
      MyApp.MetricAggregator.record_metric("test", :rand.uniform(100))
    end
  end)
  
  Task.await(task)
  
  # Verify all metrics processed
  :timer.sleep(2000)  # Wait for flush
  assert count_metrics("test") == 10_000
end

# Test client receives aggregated data
test "client receives aggregated metrics" do
  {:ok, _, socket} = subscribe_and_join(socket(), "metrics:cpu")
  
  # Trigger metric flush
  send(MyApp.MetricAggregator, :flush)
  
  assert_push "metric_update", %{avg: _, min: _, max: _}
end
```

### Production Considerations

**Monitoring:**
- Metric ingestion rate
- Broadcast latency percentiles
- Client connection count
- Buffer sizes

**Scaling:**
- Partition metrics across multiple aggregator processes
- Use distributed PubSub for multi-node
- Consider Apache Kafka for very high throughput
- Cache historical queries in Redis

### Extension Ideas

1. **Anomaly Detection**: ML-based metric anomaly alerts
2. **Forecasting**: Predict future metric values
3. **Custom Dashboards**: Drag-and-drop dashboard builder
4. **Metric Explorer**: Search and discover metrics
5. **Downsampling**: Store high-res recent, low-res historical
6. **Alerting Workflows**: PagerDuty/Slack integrations

### Real-World Application

- **Datadog/NewRelic**: Application performance monitoring
- **Grafana**: Metrics visualization
- **Trading Platforms**: Real-time market data
- **IoT Dashboards**: Sensor data visualization
- **Network Monitoring**: Live traffic analysis

---

## 📚 PROJECT 4: Multiplayer Game Server
**Difficulty:** Advanced | **Duration:** 3 weeks

### Project Overview
Build a real-time multiplayer game (e.g., Battle Royale, MOBA-style, or collaborative puzzle game) with authoritative server, client prediction, lag compensation, and cheat prevention. Handle 100+ players per game instance with 20-tick-rate updates.

**Why It Matters:** Games are the ultimate test of real-time systems—low latency, high frequency updates, state reconciliation, and strict consistency requirements. Teaches techniques applicable to any latency-sensitive application (trading, AR/VR, robotics).

### Technical Requirements

**Phoenix Channel Features:**
- High-frequency game state updates (20-60 Hz)
- Input handling with client prediction
- Server-authoritative game logic
- Lag compensation and interpolation
- Player matchmaking via channels
- Spectator mode (broadcast-only channels)
- Anti-cheat validation

**Database Schema:**
```elixir
# games table
- id, status, max_players, started_at, ended_at

# players table
- id, game_id, user_id, position_x, position_y, health, score

# game_events table
- id, game_id, event_type, data, timestamp

# match_history table
- id, user_id, game_id, final_score, duration, result
```

**Performance Targets:**
- 20-tick game loop (50ms updates)
- Input latency < 100ms
- Support 100 players per game
- Handle 2000 player actions/second
- Interpolation for smooth movement

### Architecture Design

**Channel Structure:**
```
"game:lobby" → LobbyChannel (matchmaking)
"game:*" → GameChannel (active game instance)
  ├── handle_in("player_input") → Process player actions
  ├── handle_info(:game_tick) → Broadcast state updates
  └── handle_in("chat") → In-game communication

"spectate:*" → SpectateChannel (view-only)
```

**GenServer for Game Instance:**
```elixir
defmodule MyApp.GameServer do
  use GenServer
  
  @tick_rate 50  # 20 Hz (50ms per tick)
  
  defstruct [
    :game_id,
    :players,      # %{player_id => %{x, y, health, ...}}
    :tick,         # Current tick number
    :started_at,
    :input_buffer  # Queued player inputs
  ]
  
  def start_link(game_id) do
    GenServer.start_link(__MODULE__, game_id, 
      name: via_tuple(game_id))
  end
  
  def init(game_id) do
    schedule_tick()
    
    state = %__MODULE__{
      game_id: game_id,
      players: %{},
      tick: 0,
      started_at: System.monotonic_time(:millisecond),
      input_buffer: :queue.new()
    }
    
    {:ok, state}
  end
  
  # Add player to game
  def handle_call({:join, player_id, spawn_position}, _from, state) do
    player = %{
      id: player_id,
      x: spawn_position.x,
      y: spawn_position.y,
      health: 100,
      velocity_x: 0,
      velocity_y: 0
    }
    
    players = Map.put(state.players, player_id, player)
    
    # Broadcast new player to all
    broadcast_event(state.game_id, "player_joined", %{
      player_id: player_id,
      player: player
    })
    
    {:reply, {:ok, player}, %{state | players: players}}
  end
  
  # Queue player input for next tick
  def handle_cast({:player_input, player_id, input}, state) do
    buffer = :queue.in({player_id, input, state.tick}, state.input_buffer)
    {:noreply, %{state | input_buffer: buffer}}
  end
  
  # Game tick - the heartbeat
  def handle_info(:tick, state) do
    # 1. Process all queued inputs
    {state, processed_inputs} = process_input_buffer(state)
    
    # 2. Update game physics/logic
    state = update_game_state(state)
    
    # 3. Detect collisions, apply damage, etc.
    state = handle_game_events(state)
    
    # 4. Broadcast state snapshot to all players
    broadcast_game_state(state, processed_inputs)
    
    # 5. Check win conditions
    state = check_game_end(state)
    
    # Schedule next tick
    schedule_tick()
    
    {:noreply, %{state | tick: state.tick + 1}}
  end
  
  defp process_input_buffer(state) do
    case :queue.out(state.input_buffer) do
      {{:value, {player_id, input, input_tick}}, new_buffer} ->
        # Apply input to player
        updated_player = apply_player_input(
          state.players[player_id], 
          input
        )
        
        players = Map.put(state.players, player_id, updated_player)
        state = %{state | players: players, input_buffer: new_buffer}
        
        # Recursively process remaining inputs
        process_input_buffer(state)
      
      {:empty, _} ->
        {state, []}
    end
  end
  
  defp apply_player_input(player, input) do
    # Movement with acceleration
    velocity_x = player.velocity_x + input.ax * 0.1
    velocity_y = player.velocity_y + input.ay * 0.1
    
    # Apply friction
    velocity_x = velocity_x * 0.95
    velocity_y = velocity_y * 0.95
    
    # Update position
    x = player.x + velocity_x
    y = player.y + velocity_y
    
    %{player | 
      x: clamp(x, 0, 1000),
      y: clamp(y, 0, 1000),
      velocity_x: velocity_x,
      velocity_y: velocity_y
    }
  end
  
  defp update_game_state(state) do
    # Apply physics, gravity, projectiles, etc.
    state
  end
  
  defp broadcast_game_state(state, inputs) do
    # Create snapshot with delta encoding
    snapshot = %{
      tick: state.tick,
      timestamp: System.monotonic_time(:millisecond),
      players: Enum.map(state.players, fn {id, player} ->
        %{
          id: id,
          x: round(player.x),
          y: round(player.y),
          health: player.health
        }
      end),
      inputs: inputs  # For client-side reconciliation
    }
    
    Phoenix.PubSub.broadcast(
      MyApp.PubSub,
      "game:#{state.game_id}",
      {:game_state, snapshot}
    )
  end
  
  defp schedule_tick do
    Process.send_after(self(), :tick, @tick_rate)
  end
  
  defp via_tuple(game_id) do
    {:via, Registry, {MyApp.GameRegistry, game_id}}
  end
  
  defp clamp(value, min, max) do
    value |> max(min) |> min(max)
  end
end
```

**Client-Side Implementation:**
```javascript
// Client-side prediction and reconciliation
class GameClient {
  constructor(socket, gameId) {
    this.socket = socket
    this.channel = socket.channel(`game:${gameId}`, {})
    
    this.localPlayer = null
    this.otherPlayers = new Map()
    this.inputSequence = 0
    this.pendingInputs = []  // For reconciliation
    
    this.serverTick = 0
    this.interpolationDelay = 100  // ms behind server
    this.renderStates = []  // Snapshots for interpolation
    
    this.setupChannel()
    this.startGameLoop()
  }
  
  setupChannel() {
    this.channel.join()
      .receive("ok", (resp) => {
        this.localPlayer = resp.player
        console.log("Joined game:", resp)
      })
      .receive("error", (resp) => {
        console.error("Failed to join:", resp)
      })
    
    // Receive game state updates from server
    this.channel.on("game_state", (snapshot) => {
      this.receiveGameState(snapshot)
    })
    
    this.channel.on("player_joined", (data) => {
      this.otherPlayers.set(data.player_id, data.player)
    })
    
    this.channel.on("player_left", (data) => {
      this.otherPlayers.delete(data.player_id)
    })
  }
  
  startGameLoop() {
    // Client runs at 60 FPS
    setInterval(() => {
      this.processInput()
      this.render()
    }, 1000 / 60)
  }
  
  processInput() {
    // Read keyboard/mouse input
    const input = {
      ax: this.getAxisX(),  // -1, 0, or 1
      ay: this.getAxisY(),
      actions: this.getActions(),  // shoot, jump, etc.
      sequence: this.inputSequence++,
      timestamp: Date.now()
    }
    
    // 1. Apply input locally (client prediction)
    this.applyInputLocally(input)
    
    // 2. Store for reconciliation
    this.pendingInputs.push(input)
    
    // 3. Send to server
    this.channel.push("player_input", input)
  }
  
  applyInputLocally(input) {
    // Apply same physics as server
    this.localPlayer.velocity_x += input.ax * 0.1
    this.localPlayer.velocity_y += input.ay * 0.1
    
    this.localPlayer.velocity_x *= 0.95
    this.localPlayer.velocity_y *= 0.95
    
    this.localPlayer.x += this.localPlayer.velocity_x
    this.localPlayer.y += this.localPlayer.velocity_y
  }
  
  receiveGameState(snapshot) {
    this.serverTick = snapshot.tick
    
    // Store for interpolation
    this.renderStates.push({
      timestamp: snapshot.timestamp,
      players: snapshot.players
    })
    
    // Keep only recent states
    const cutoff = Date.now() - 1000
    this.renderStates = this.renderStates.filter(s => 
      s.timestamp > cutoff
    )
    
    // Reconcile local player with server
    this.reconcilePlayerState(snapshot)
    
    // Update other players (interpolated)
    this.updateOtherPlayers(snapshot.players)
  }
  
  reconcilePlayerState(snapshot) {
    // Find our player in server snapshot
    const serverPlayer = snapshot.players.find(p => 
      p.id === this.localPlayer.id
    )
    
    if (!serverPlayer) return
    
    // Check if prediction was correct
    const posError = Math.sqrt(
      Math.pow(serverPlayer.x - this.localPlayer.x, 2) +
      Math.pow(serverPlayer.y - this.localPlayer.y, 2)
    )
    
    if (posError > 5) {
      // Significant misprediction - reset to server state
      this.localPlayer.x = serverPlayer.x
      this.localPlayer.y = serverPlayer.y
      
      // Re-apply pending inputs that server hasn't seen yet
      const unconfirmedInputs = this.pendingInputs.filter(input =>
        input.sequence > snapshot.last_processed_input
      )
      
      unconfirmedInputs.forEach(input => {
        this.applyInputLocally(input)
      })
    }
    
    // Remove confirmed inputs
    this.pendingInputs = this.pendingInputs.filter(input =>
      input.sequence > snapshot.last_processed_input
    )
  }
  
  updateOtherPlayers(players) {
    players.forEach(player => {
      if (player.id !== this.localPlayer.id) {
        this.otherPlayers.set(player.id, player)
      }
    })
  }
  
  render() {
    const now = Date.now()
    const renderTime = now - this.interpolationDelay
    
    // Find two states to interpolate between
    let from = null, to = null
    
    for (let i = 0; i < this.renderStates.length - 1; i++) {
      if (this.renderStates[i].timestamp <= renderTime &&
          renderTime <= this.renderStates[i + 1].timestamp) {
        from = this.renderStates[i]
        to = this.renderStates[i + 1]
        break
      }
    }
    
    if (!from || !to) {
      // Not enough data, render latest
      this.renderPlayers(this.otherPlayers)
      return
    }
    
    // Interpolate between states
    const total = to.timestamp - from.timestamp
    const progress = (renderTime - from.timestamp) / total
    
    const interpolated = new Map()
    
    from.players.forEach(fromPlayer => {
      const toPlayer = to.players.find(p => p.id === fromPlayer.id)
      if (!toPlayer) return
      
      interpolated.set(fromPlayer.id, {
        id: fromPlayer.id,
        x: lerp(fromPlayer.x, toPlayer.x, progress),
        y: lerp(fromPlayer.y, toPlayer.y, progress),
        health: toPlayer.health  // Don't interpolate discrete values
      })
    })
    
    this.renderPlayers(interpolated)
  }
  
  renderPlayers(players) {
    // Clear canvas and draw all players
    ctx.clearRect(0, 0, canvas.width, canvas.height)
    
    // Draw local player (from predicted state)
    this.drawPlayer(this.localPlayer, 'blue')
    
    // Draw other players (from interpolated state)
    players.forEach(player => {
      if (player.id !== this.localPlayer.id) {
        this.drawPlayer(player, 'red')
      }
    })
  }
  
  drawPlayer(player, color) {
    ctx.fillStyle = color
    ctx.beginPath()
    ctx.arc(player.x, player.y, 10, 0, Math.PI * 2)
    ctx.fill()
    
    // Health bar
    ctx.fillStyle = 'red'
    ctx.fillRect(player.x - 15, player.y - 20, 30, 5)
    ctx.fillStyle = 'green'
    ctx.fillRect(player.x - 15, player.y - 20, 30 * (player.health / 100), 5)
  }
  
  getAxisX() {
    if (keysPressed.has('ArrowLeft') || keysPressed.has('a')) return -1
    if (keysPressed.has('ArrowRight') || keysPressed.has('d')) return 1
    return 0
  }
  
  getAxisY() {
    if (keysPressed.has('ArrowUp') || keysPressed.has('w')) return -1
    if (keysPressed.has('ArrowDown') || keysPressed.has('s')) return 1
    return 0
  }
}

function lerp(a, b, t) {
  return a + (b - a) * t
}
```

### Implementation Phases

**Phase 1: Basic Game Loop (Days 1-5)**
- Server-side game tick at 20 Hz
- Player join/leave handling
- Basic movement input
- State broadcasting

**Phase 2: Client Prediction (Days 6-10)**
- Client-side input prediction
- Server reconciliation
- Input buffering and replay
- Position error correction

**Phase 3: Advanced Networking (Days 11-16)**
- Entity interpolation for smooth movement
- Lag compensation for shooting
- Delta compression (only send changes)
- Anti-cheat validation

**Phase 4: Production Polish (Days 17-21)**
- Matchmaking system
- Spectator mode
- Game replays
- Performance optimization
- Load testing 100 players

### Key Learning Outcomes

1. **Authoritative Server Pattern**: Why server must be source of truth
2. **Client Prediction**: Reducing perceived latency
3. **Server Reconciliation**: Correcting mispredictions
4. **Entity Interpolation**: Smooth rendering of network state
5. **Lag Compensation**: Fair hit detection with variable latency
6. **Tick-Based Architecture**: Fixed timestep game loops
7. **Input Buffering**: Handling out-of-order messages
8. **Delta Encoding**: Bandwidth optimization

### Common Pitfalls

**1. Trusting Client Input**
```elixir
# ❌ BAD: Client says "I'm here"
def handle_in("move", %{"x" => x, "y" => y}, socket) do
  update_player(socket.assigns.player_id, %{x: x, y: y})
end

# ✅ GOOD: Server validates and computes position
def handle_in("input", %{"ax" => ax, "ay" => ay}, socket) do
  # Server applies physics, checks collisions, etc.
  GenServer.cast(game_server, {:player_input, player_id, %{ax: ax, ay: ay}})
end
```

**2. Not Interpolating Other Players**
- Problem: Choppy movement at 20 Hz
- Solution: Render delayed + interpolate between states

**3. Synchronizing Time**
- Problem: Client and server clocks differ
- Solution: Use tick numbers, not timestamps

**4. Packet Loss**
- Problem: Dropped UDP-like behavior needed
- Solution: Phoenix Channels provides reliability, but implement delta updates

### Testing Strategy

```elixir
# Test game tick consistency
test "game ticks at 20 Hz" do
  {:ok, pid} = GameServer.start_link("game-123")
  
  :timer.sleep(1000)
  
  state = :sys.get_state(pid)
  assert state.tick >= 18 and state.tick <= 22
end

# Test input reconciliation
test "applies inputs in correct order" do
  game = setup_game_with_player()
  
  # Send inputs with sequence numbers
  push(socket, "player_input", %{ax: 1, sequence: 1})
  push(socket, "player_input", %{ax: -1, sequence: 2})
  
  :timer.sleep(100)  # Wait for tick
  
  # Player should have moved right then left
  player = get_player_state(game, player_id)
  assert player.x == initial_x  # Net zero movement
end

# Load test
test "handles 100 concurrent players" do
  game_id = "stress-test"
  {:ok, _} = GameServer.start_link(game_id)
  
  players = for i <- 1..100 do
    Task.async(fn ->
      {:ok, _, socket} = join_game(game_id, user_id: i)
      
      # Send inputs for 30 seconds
      for _ <- 1..600 do
        push(socket, "player_input", random_input())
        :timer.sleep(50)
      end
    end)
  end
  
  Task.await_many(players, 35_000)
  
  # Verify game still responsive
  assert GameServer.get_tick(game_id) > 600
end
```

### Production Considerations

**Monitoring:**
- Tick rate stability (should be exactly 20 Hz)
- Player input latency (push to broadcast)
- Connection quality per player
- Desync rate (prediction errors)

**Scaling:**
- Each game is isolated GenServer
- Use Horde for distributed game instances
- 1 node = ~100 concurrent games
- WebRTC for voice chat

**Anti-Cheat:**
```elixir
def validate_input(input) do
  # Check input magnitude
  if abs(input.ax) > 1 or abs(input.ay) > 1 do
    {:error, :invalid_input}
  end
  
  # Check input rate
  if player_input_rate_exceeded?(player_id) do
    {:error, :rate_limit}
  end
  
  {:ok, input}
end
```

### Extension Ideas

1. **Replay System**: Record and playback matches
2. **Ranked Matchmaking**: ELO-based pairing
3. **Battle Royale**: Shrinking play area
4. **Abilities System**: Cooldown-based skills
5. **Team Voice Chat**: WebRTC integration
6. **Tournaments**: Bracket system
7. **Anti-Cheat ML**: Detect suspicious patterns

### Real-World Application

- **Fortnite/PUBG**: Battle royale games
- **League of Legends**: MOBA real-time strategy
- **Rocket League**: Fast-paced physics-based games
- **Among Us**: Multiplayer social deduction
- **Agar.io**: Massive multiplayer casual games

---

## 📚 PROJECT 5: Live Auction Platform
**Difficulty:** Intermediate | **Duration:** 2 weeks

### Project Overview
Build an eBay-style live auction system with real-time bidding, countdown timers, bid history, automatic outbid notifications, and anti-sniping features. Support thousands of concurrent auctions with real-time price updates.

**Why It Matters:** Auctions combine multiple challenging patterns: real-time updates, transactional consistency, time-critical events, notification systems, and handling high-value financial transactions. Teaches you to build systems where timing and correctness are absolutely critical.

### Technical Requirements

**Phoenix Channel Features:**
- Real-time bid broadcasting
- Countdown timer synchronization
- Automatic bid increments
- Outbid notifications
- Auction ending with anti-snipe extension
- Bid validation and conflict resolution

**Database Schema:**
```elixir
# auctions table
- id, title, description, starting_price, current_price, 
  reserve_price, ends_at, status, winner_id

# bids table
- id, auction_id, user_id, amount, bid_at, status

# autobids table
- id, auction_id, user_id, max_amount, active

# notifications table
- id, user_id, auction_id, type, sent_at
```

**Performance Targets:**
- Bid processing < 100ms
- Support 10,000 concurrent auctions
- Handle 100 bids/second system-wide
- Timer accuracy within 1 second
- Zero double-bidding or race conditions

### Architecture Design

**Channel Structure:**
```
"auction:*" → AuctionChannel
  ├── handle_in("place_bid") → Process bid
  ├── handle_in("set_autobid") → Auto-bidding
  ├── handle_info(:check_ending) → Monitor time
  └── Presence for active bidders

"user:*" → UserChannel (personal notifications)
```

**GenServer for Auction Management:**
```elixir
defmodule MyApp.AuctionServer do
  use GenServer
  
  def start_link(auction_id) do
    GenServer.start_link(__MODULE__, auction_id,
      name: via(auction_id))
  end
  
  def init(auction_id) do
    auction = Auctions.get_auction!(auction_id)
    
    # Schedule ending check
    schedule_check()
    
    state = %{
      auction_id: auction_id,
      current_price: auction.current_price,
      highest_bidder: nil,
      ends_at: auction.ends_at,
      bid_count: 0,
      anti_snipe_extended: false
    }
    
    {:ok, state}
  end
  
  def place_bid(auction_id, user_id, amount) do
    GenServer.call(via(auction_id), {:place_bid, user_id, amount})
  end
  
  def handle_call({:place_bid, user_id, amount}, _from, state) do
    # Validate bid
    case validate_bid(state, user_id, amount) do
      :ok ->
        # Create bid in database (atomic)
        case Auctions.create_bid(%{
          auction_id: state.auction_id,
          user_id: user_id,
          amount: amount
        }) do
          {:ok, bid} ->
            # Update state
            new_state = %{state |
              current_price: amount,
              highest_bidder: user_id,
              bid_count: state.bid_count + 1
            }
            
            # Check for anti-snipe (bid in last 2 minutes)
            new_state = check_anti_snipe(new_state)
            
            # Broadcast bid
            broadcast_bid(bid, new_state)
            
            # Notify outbid users
            notify_outbid_users(state.highest_bidder, amount)
            
            # Process autobids
            process_autobids(new_state)
            
            {:reply, {:ok, bid}, new_state}
          
          {:error, changeset} ->
            {:reply, {:error, changeset}, state}
        end
      
      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end
  
  defp validate_bid(state, user_id, amount) do
    cond do
      DateTime.compare(DateTime.utc_now(), state.ends_at) != :lt ->
        {:error, "Auction has ended"}
      
      user_id == state.highest_bidder ->
        {:error, "You are already the highest bidder"}
      
      amount <= state.current_price ->
        {:error, "Bid must be higher than current price"}
      
      amount < state.current_price + minimum_increment(state.current_price) ->
        {:error, "Bid increment too small"}
      
      true ->
        :ok
    end
  end
  
  defp check_anti_snipe(state) do
    time_left = DateTime.diff(state.ends_at, DateTime.utc_now())
    
    # If bid placed in last 2 minutes, extend by 2 minutes
    if time_left < 120 and not state.anti_snipe_extended do
      new_ends_at = DateTime.add(state.ends_at, 120, :second)
      
      Auctions.update_auction(state.auction_id, %{ends_at: new_ends_at})
      
      broadcast_time_extension(state.auction_id, new_ends_at)
      
      %{state | ends_at: new_ends_at, anti_snipe_extended: true}
    else
      state
    end
  end
  
  def handle_info(:check_ending, state) do
    if DateTime.compare(DateTime.utc_now(), state.ends_at) != :lt do
      # Auction ended
      end_auction(state)
      {:stop, :normal, state}
    else
      schedule_check()
      {:noreply, state}
    end
  end
  
  defp end_auction(state) do
    Auctions.end_auction(state.auction_id, state.highest_bidder)
    
    Phoenix.PubSub.broadcast(
      MyApp.PubSub,
      "auction:#{state.auction_id}",
      {:auction_ended, %{
        winner_id: state.highest_bidder,
        final_price: state.current_price
      }}
    )
    
    # Notify winner
    if state.highest_bidder do
      Notifications.send_winner_notification(state.highest_bidder, state.auction_id)
    end
  end
  
  defp schedule_check do
    Process.send_after(self(), :check_ending, 1_000)
  end
  
  defp via(auction_id) do
    {:via, Registry, {MyApp.AuctionRegistry, auction_id}}
  end
end
```

**Remaining Projects Summary:**

---

## 📚 PROJECT 6: IoT Device Network
**Difficulty:** Advanced | **Duration:** 2-3 weeks

Real-time monitoring and control of IoT devices. Handles device authentication, telemetry streaming, command/control, firmware updates, and offline queueing.

**Key Concepts:** Device management at scale, MQTT-like patterns, offline handling, binary data streaming, device authentication.

---

## 📚 PROJECT 7: Live Notification System
**Difficulty:** Intermediate | **Duration:** 2 weeks  

Multi-channel notification system (in-app, push, email) with real-time delivery, read receipts, notification preferences, and delivery guarantees.

**Key Concepts:** Fanout patterns, notification routing, delivery tracking, cross-platform integration, rate limiting.

---

## 📚 PROJECT 8: Distributed Trading Platform
**Difficulty:** Advanced | **Duration:** 3 weeks

Real-time order book for financial trading with market/limit orders, order matching engine, real-time price feeds, and portfolio updates.

**Key Concepts:** Order matching algorithms, distributed transactions, exactly-once semantics, high-frequency updates, market data distribution.

---

## 📚 PROJECT 9: Multi-Node Video Streaming
**Difficulty:** Advanced | **Duration:** 3 weeks

Live video streaming platform with rooms, WebRTC signaling, recording, and chat. Multi-node deployment with Phoenix.Tracker.

**Key Concepts:** WebRTC signaling over channels, distributed PubSub, Phoenix.Tracker for presence across nodes, media server integration.

---

## 📚 PROJECT 10: Enterprise Monitoring System
**Difficulty:** Expert | **Duration:** 3-4 weeks

Production-grade monitoring platform combining metrics, logs, traces, and alerts. Multi-tenant with RBAC, distributed across multiple nodes.

**Key Concepts:** Multi-tenancy, RBAC, distributed state, high-throughput ingestion, query optimization, alerting workflows, libcluster deployment.

---

## 🎓 CURRICULUM PROGRESSION SUMMARY

### Foundation (Projects 1-2) - 3-4 weeks
- Master basic channel lifecycle
- Authentication and authorization
- Presence tracking
- Client-side integration
- Testing fundamentals

### Intermediate (Projects 3-5, 7) - 8-10 weeks
- High-throughput scenarios
- Data streaming and aggregation
- Time-based systems
- Transactional consistency
- Notification patterns

### Advanced (Projects 4, 6, 8-10) - 12-15 weeks
- Multi-node deployment
- Distributed state management
- High-frequency real-time systems
- Production-grade architectures
- Scaling and performance optimization

---

## 📋 LEARNING ROADMAP

### Weeks 1-4: Foundation
**Project 1** - Build complete understanding of channels
- Complete all 4 phases
- Write comprehensive tests
- Deploy to production environment
- Monitor and optimize

**Project 2** - Learn conflict resolution
- Implement OT algorithm
- Handle high-frequency updates
- Test convergence extensively

### Weeks 5-10: Intermediate Patterns
**Project 3** - Data streaming
**Project 5** - Time-critical systems
**Project 7** - Notification patterns

Focus: Real-world patterns, testing, performance

### Weeks 11-25: Advanced Systems
**Projects 4, 6, 8-10** - Production-grade distributed systems

Focus: Multi-node deployment, scaling, monitoring, production readiness

---

## 🔧 ESSENTIAL TOOLS & LIBRARIES

### Development
```elixir
# mix.exs dependencies
{:phoenix, "~> 1.7"},
{:phoenix_live_view, "~> 0.20"},
{:phoenix_pubsub, "~> 2.1"},
{:libcluster, "~> 3.3"},  # Multi-node
{:horde, "~> 0.9"},       # Distributed supervisor
{:telemetry, "~> 1.0"},
{:telemetry_metrics, "~> 0.6"},
{:telemetry_poller, "~> 1.0"}
```

### Testing
```elixir
{:ex_machina, "~> 2.7", only: :test},
{:stream_data, "~> 0.6", only: :test},  # Property testing
{:mox, "~> 1.0", only: :test}
```

### Monitoring
- AppSignal / NewRelic / Datadog
- Phoenix LiveDashboard
- Observer (:observer.start())
- Recon for production debugging

### Load Testing
- k6 (https://k6.io/)
- Tsung for WebSocket load testing
- Apache Bench for HTTP

---

## 📚 RECOMMENDED READING

### Official Documentation
1. [Phoenix Channels Guide](https://hexdocs.pm/phoenix/channels.html)
2. [Phoenix.PubSub](https://hexdocs.pm/phoenix_pubsub/Phoenix.PubSub.html)
3. [Phoenix.Presence](https://hexdocs.pm/phoenix/Phoenix.Presence.html)
4. [Phoenix.Tracker](https://hexdocs.pm/phoenix/Phoenix.Tracker.html)

### Books
1. **"Programming Phoenix"** by Chris McCord - Chapters on Channels
2. **"Real-Time Phoenix"** by Stephen Bussey - Entire book on real-time Elixir
3. **"Designing Data-Intensive Applications"** by Martin Kleppmann - Distributed systems theory

### Papers & Articles
1. "Fast and Scalable Channels" - Phoenix blog
2. Operational Transformation algorithms
3. CRDT papers by Marc Shapiro
4. "CAP Theorem" and distributed systems

---

## 🎯 MASTERY CHECKLIST

By completing this curriculum, you will be able to:

### Core Competencies
✅ Build production-grade real-time applications
✅ Design scalable channel architectures
✅ Implement proper authentication and authorization
✅ Handle high-frequency updates efficiently
✅ Test channels comprehensively
✅ Deploy multi-node Phoenix applications
✅ Monitor and debug real-time systems
✅ Optimize for performance and scale

### Advanced Skills
✅ Implement operational transformation/CRDTs
✅ Build authoritative server architectures
✅ Handle distributed state correctly
✅ Design for fault tolerance
✅ Implement backpressure and rate limiting
✅ Build multi-tenant systems
✅ Handle security at scale

### Professional Practices
✅ Write production-quality code
✅ Implement comprehensive testing strategies
✅ Monitor system health and performance
✅ Debug production issues effectively
✅ Document architectural decisions
✅ Scale systems horizontally
✅ Ensure data consistency and correctness

---

## 🚀 NEXT STEPS

### After Completing Projects 1-2
- Deploy to production (Fly.io/Render/Heroku)
- Set up monitoring
- Write technical blog post
- Contribute to open-source Phoenix projects

### After Completing Projects 3-7
- Build your own project combining patterns
- Speak at local Elixir meetup
- Mentor junior developers
- Consult on real-time architecture

### After Completing All Projects
- You're ready for senior/staff engineer roles
- Can architect real-time systems from scratch
- Mentor teams on Phoenix Channels
- Contribute advanced features to Phoenix

---

## 💡 FINAL ADVICE

1. **Build, Don't Just Read**: Theory without practice is useless
2. **Test Everything**: Real-time systems are hard to debug
3. **Start Simple**: Master basics before advanced patterns
4. **Deploy Early**: Production teaches you things development can't
5. **Join Community**: Elixir Forum, Discord, local meetups
6. **Read Code**: Study Phoenix source code, especially Channels
7. **Measure Performance**: Always benchmark, never assume
8. **Document Decisions**: Your future self will thank you

**Remember**: Mastery takes time. Each project builds on previous knowledge. Don't rush—do them thoroughly, test extensively, and deploy to production. By the end, you'll be a confident, production-ready Phoenix Channels expert.

---

## 📞 COMMUNITY RESOURCES

- **Elixir Forum**: https://elixirforum.com
- **Elixir Slack**: https://elixir-slackin.herokuapp.com
- **Phoenix Discord**: https://discord.gg/elixir
- **ElixirConf**: Annual conference
- **Local Meetups**: Search Meetup.com

**You've got this! Start with Project 1 and build your way to mastery. 🚀**



### 1. Essential Core Messaging

These are the non-negotiables. Without these, it is just a prototype.

* **Real-Time Messaging:** Instant delivery using WebSockets (Socket.io/Phoenix Channels) with extremely low latency.
* **Message History (Persistence):** Messages are saved to a database (PostgreSQL/MongoDB) and loaded when the user logs in on a new device.
* **Unread Message Count:** Badges showing how many messages are waiting in each chat.
* **Typing Indicators:** Real-time dots showing when the other person is typing.
* **Sent / Delivered / Read Receipts:**
* *One check:* Sent to server.
* *Two checks:* Delivered to recipient's device.
* *Blue checks:* Read by recipient.



### 2. User Presence & State

* **Online/Offline Status:** Real-time indicators (Green dot / Grey dot) based on socket connection.
* **"Last Seen" Timestamp:** "Last active at 10:45 AM."
* **Custom Status Messages:** Users can set text like "In a meeting" or "Vacation."
* **Active/Idle Detection:** Automatically marking a user as "Away" if they haven't moved their mouse or touched the screen for 5 minutes.

### 3. Rich Media & Content

* **File Attachments:** Uploading and sending PDFs, images, and archives.
* **Image/Video Preview:** Inline rendering of media so users don't have to download to view.
* **Voice Notes:** Recording audio directly in the chat interface (Crucial for mobile users).
* **Link Previews:** Automatically scraping metadata (OpenGraph tags) to show a title, description, and image for shared URLs.
* **Emoji Picker:** Integrated support for standard emoji sets.

### 4. Group Chat Capabilities

* **Group Creation:** Adding multiple users to a single channel.
* **Group Management:**
* Admin roles (who can add/remove members).
* Edit Group Info (Name, Avatar).


* **Mentions (@user):** Tagging specific users to trigger a notification even if they have the group muted.
* **Reply / Threading:** Quoting a specific message to reply to it directly, keeping conversations organized.

### 5. Advanced UX & Quality of Life

* **Offline Support:** Using a local database (like SQLite or IndexedDB) so users can read history and queue messages to send when the internet returns.
* **Push Notifications:** Sending alerts to mobile (FCM/APNS) or desktop browsers when the app is closed.
* **Search Functionality:**
* *Global Search:* Finding a user or group.
* *Message Search:* Finding specific text inside a conversation history.


* **Infinite Scroll / Pagination:** Loading older messages seamlessly as the user scrolls up.
* **Message Editing & Deletion:** Allowing users to fix typos or delete messages (either "delete for me" or "delete for everyone").

### 6. Security & Privacy

* **Authentication:** Secure Login/Signup (JWT tokens, OAuth with Google/GitHub).
* **End-to-End Encryption (E2EE):** Ensuring even the server admin cannot read the messages (Signal Protocol).
* **Block / Mute User:** preventing harassment.
* **Report User:** Flagging abusive content for moderation.

### 7. If Building for Customer Support (Business Context)

Since you mentioned "Support Agent" in your code earlier, you might also need:

* **Canned Responses:** Shortcuts (e.g., `/hello`) that expand into full pre-written greeting paragraphs.
* **Ticket Conversion:** Turning a chat conversation into a support ticket (e.g., Jira/Zendesk integration).
* **Auto-Assignment:** Routing new chats to the next available agent.
* **Chat Rating/Feedback:** Asking the user "How was your support?" after the session ends.

**Next Step:** Which of these categories is the highest priority for your current project? I can help you design the database schema for it.