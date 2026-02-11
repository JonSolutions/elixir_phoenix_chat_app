defmodule ChatAppWeb.RoomChannel do
  use Phoenix.Channel
  alias ChatAppWeb.Presence

  # Constants
  @upload_dir "priv/static/uploads"
  @max_file_size 50 * 1024 * 1024 # 50 MB

  def join("room:" <> room_id, params, socket) do
    username = Map.get(params, "username", "Anonymous")

    # 1. FIX: Get or Generate user_id
    user_id = Map.get(params, "user_id") || Ecto.UUID.generate()

    send(self(), {:after_join, username})

    # 2. FIX: Assign user_id to socket so it exists later
    socket = assign(socket, %{
      room_id: room_id,
      username: username,
      user_id: user_id
    })

    {:ok, socket}
  end

  def handle_info({:after_join, username}, socket) do
    push(socket, "welcome", %{
      message: "Welcome #{username}!",
      users: ["System", username],
      room: socket.assigns.room_id
    })

    broadcast_from(socket, "user_joined", %{
      username: username,
      users: ["System", username]
    })

    {:ok, _} = Presence.track(socket, socket.assigns.user_id, %{
      online_at: inspect(System.system_time(:second)),
      status: "online"
    })

    push(socket, "presence_state", Presence.list(socket))

    {:noreply, socket}
  end

  def handle_in("new_msg", payload, socket) do
    # 3. FIX: Use ID from client to prevent duplicates
    msg_id = Map.get(payload, "id") || Ecto.UUID.generate()

    broadcast!(socket, "new_msg", Map.merge(payload, %{
      id: msg_id,
      user: socket.assigns.username,
      user_id: socket.assigns.user_id,
      timestamp: DateTime.utc_now(),
      room: socket.assigns.room_id
    }))

    {:noreply, socket}
  end

  def handle_in("typing", payload, socket) do
    broadcast_from(socket, "typing", Map.merge(payload, %{
      username: socket.assigns.username
    }))

    {:noreply, socket}
  end

  # --- UPLOAD HANDLERS ---

  def handle_in("upload:start", %{"name" => name, "size" => size, "type" => type}, socket) do
    cond do
      size > @max_file_size ->
        {:reply, {:error, %{reason: "File too large"}}, socket}

      true ->
        temp_id = Ecto.UUID.generate()
        temp_path = Path.join(System.tmp_dir!(), temp_id)

        case File.open(temp_path, [:write, :binary]) do
          {:ok, file_handle} ->
            new_socket = assign(socket, :current_upload, %{
              handle: file_handle,
              path: temp_path,
              name: name,
              type: type,
              size: size
            })
            {:reply, :ok, new_socket}

          {:error, _reason} ->
            {:reply, {:error, %{reason: "Failed to initialize upload"}}, socket}
        end
    end
  end

  def handle_in("upload:chunk", %{"data" => base64_data}, socket) do
    case socket.assigns[:current_upload] do
      nil ->
        {:reply, {:error, %{reason: "No active upload session"}}, socket}

      %{handle: file_handle} ->
        case Base.decode64(base64_data) do
          {:ok, binary_data} ->
            IO.binwrite(file_handle, binary_data)
            {:reply, :ok, socket}

          :error ->
            {:reply, {:error, %{reason: "Corrupt data chunk"}}, socket}
        end
    end
  end

  def handle_in("upload:finish", payload, socket) do
    upload = socket.assigns[:current_upload]

    # 4. FIX: Get message_id and caption
    caption = Map.get(payload, "caption", "")
    # message_id = Map.get(payload, "message_id") || Ecto.UUID.generate()
    message_id = payload["message_id"]

    if upload do
      File.close(upload.handle)
      File.mkdir_p!(@upload_dir)

      safe_filename = "#{Ecto.UUID.generate()}-#{upload.name}"
      dest_path = Path.join(@upload_dir, safe_filename)

      File.rename(upload.path, dest_path)

      public_url = "/uploads/#{safe_filename}"

      attachment_payload = %{
        url: public_url,
        type: if(String.starts_with?(upload.type, "image"), do: "image", else: "file"),
        name: upload.name,
        mimeType: upload.type
      }

      # 5. FIX: Broadcast to EVERYONE (including sender) using the correct ID
      broadcast!(socket, "new_msg", %{
        id: message_id,
        message: caption,
        attachment: attachment_payload,
        user_id: socket.assigns.user_id, # This relies on fix #2
        user: socket.assigns.username,
        timestamp: DateTime.utc_now()
      })

      {:reply, :ok, assign(socket, :current_upload, nil)}
    else
      {:reply, {:error, %{reason: "Upload not found"}}, socket}
    end
  end

  def handle_in("ping", _payload, socket) do
    {:reply, {:ok, %{message: "pong", room: socket.assigns.room_id}}, socket}
  end
end
