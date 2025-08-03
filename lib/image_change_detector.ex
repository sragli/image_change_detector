defmodule ImageChangeDetector do
  @moduledoc """
  Processes a series of images and detects changes between consecutive images,
  returning the center positions {x, y} of all detected changes.
  Uses eVision (OpenCV) for image processing.
  """

  alias Evision, as: Cv

  @doc """
  Processes a list of image paths and returns change points for each image
  compared to the previous one.

  ## Parameters
  - `image_paths`: List of file paths to images
  - `opts`: Options for change detection
    - `:threshold` - Difference threshold (0-255, default: 30)
    - `:min_area` - Minimum area of change to detect (default: 100 pixels)
    - `:blur_kernel` - Gaussian blur kernel size (default: 5)
    - `:morph_kernel` - Morphological operation kernel size (default: 3)

  ## Returns
  List of tuples: `{image_index, [{x, y}, ...]}`
  """
  def detect_changes(image_paths, opts \\ []) do
    threshold = Keyword.get(opts, :threshold, 30)
    min_area = Keyword.get(opts, :min_area, 100)
    blur_kernel = Keyword.get(opts, :blur_kernel, 5)
    morph_kernel = Keyword.get(opts, :morph_kernel, 3)

    image_paths
    |> Enum.with_index()
    |> Enum.reduce({nil, []}, fn {path, index}, {prev_image, results} ->
      current_image = load_and_preprocess_image(path, blur_kernel)

      changes = if prev_image do
        find_change_centers(prev_image, current_image, threshold, min_area, morph_kernel)
      else
        []  # No changes for first image
      end

      {current_image, [{index, changes} | results]}
    end)
    |> elem(1)
    |> Enum.reverse()
  end

  @doc """
  Alternative function that processes images from binary data instead of file paths.
  """
  def detect_changes_from_binaries(image_binaries, opts \\ []) do
    threshold = Keyword.get(opts, :threshold, 30)
    min_area = Keyword.get(opts, :min_area, 100)
    blur_kernel = Keyword.get(opts, :blur_kernel, 5)
    morph_kernel = Keyword.get(opts, :morph_kernel, 3)

    image_binaries
    |> Enum.with_index()
    |> Enum.reduce({nil, []}, fn {binary, index}, {prev_image, results} ->
      current_image = decode_and_preprocess_image(binary, blur_kernel)

      changes = if prev_image do
        find_change_centers(prev_image, current_image, threshold, min_area, morph_kernel)
      else
        []
      end

      {current_image, [{index, changes} | results]}
    end)
    |> elem(1)
    |> Enum.reverse()
  end

  defp load_and_preprocess_image(path, blur_kernel) do
    image = Cv.imread(path)
    preprocess_image(image, blur_kernel)
  end

  defp decode_and_preprocess_image(binary, blur_kernel) do
    image = Cv.imdecode(binary, Cv.Constant.cv_IMREAD_COLOR())
    preprocess_image(image, blur_kernel)
  end

  defp preprocess_image({:error, error}, _) do
    IO.warn("Error processing image: #{error}")
  end

  defp preprocess_image(image, blur_kernel) do
    gray = Cv.cvtColor(image, Cv.Constant.cv_COLOR_BGR2GRAY())

    # Ensure kernel size is odd
    kernel_size = if rem(blur_kernel, 2) == 0, do: blur_kernel + 1, else: blur_kernel

    Cv.gaussianBlur(gray, {kernel_size, kernel_size}, 0)
  end

  defp find_change_centers(prev_image, current_image, threshold, min_area, morph_kernel) do
    # Calculate absolute difference between images
    diff = Cv.absdiff(prev_image, current_image)

    # Apply threshold to create binary image
    {_, binary} = Cv.threshold(diff, threshold, 255, Cv.Constant.cv_THRESH_BINARY())

    # Apply morphological operations to clean up the binary image
    kernel = Cv.getStructuringElement(
      Cv.Constant.cv_MORPH_ELLIPSE(),
      {morph_kernel, morph_kernel}
    )

    # Close small gaps
    closed = Cv.morphologyEx(binary, Cv.Constant.cv_MORPH_CLOSE(), kernel)

    # Open to remove small noise
    cleaned = Cv.morphologyEx(closed, Cv.Constant.cv_MORPH_OPEN(), kernel)

    # Find contours (connected components)
    {contours, _hierarchy} = Cv.findContours(
      cleaned,
      Cv.Constant.cv_RETR_EXTERNAL(),
      Cv.Constant.cv_CHAIN_APPROX_SIMPLE()
    )

    # Filter contours by area and calculate centers
    contours
    |> Enum.filter(fn contour ->
      area = Cv.contourArea(contour)
      area >= min_area
    end)
    |> Enum.map(&calculate_contour_center/1)
  end

  defp calculate_contour_center(contour) do
    # Calculate moments to find centroid
    moments = Cv.moments(contour)

    # Avoid division by zero
    m00 = Map.get(moments, :m00, 0.0)

    if m00 > 0 do
      cx = Map.get(moments, :m10, 0.0) / m00
      cy = Map.get(moments, :m01, 0.0) / m00
      {round(cx), round(cy)}
    else
      # Fallback: use bounding box center
      {x, y, w, h} = Cv.boundingRect(contour)
      {x + div(w, 2), y + div(h, 2)}
    end
  end

  @doc """
  Helper function to process a single image pair and return change centers.
  Useful for testing or processing individual image pairs.
  """
  def detect_changes_between_pair(image_path1, image_path2, opts \\ []) do
    threshold = Keyword.get(opts, :threshold, 30)
    min_area = Keyword.get(opts, :min_area, 100)
    blur_kernel = Keyword.get(opts, :blur_kernel, 5)
    morph_kernel = Keyword.get(opts, :morph_kernel, 3)

    img1 = load_and_preprocess_image(image_path1, blur_kernel)
    img2 = load_and_preprocess_image(image_path2, blur_kernel)

    find_change_centers(img1, img2, threshold, min_area, morph_kernel)
  end

  @doc """
  Utility function to visualize changes by creating an overlay image.
  Returns the path to the generated overlay image.
  """
  def create_change_overlay(image_path, changes, output_path, opts \\ []) do
    marker_size = Keyword.get(opts, :marker_size, 10)
    marker_color = Keyword.get(opts, :marker_color, {0, 0, 255})  # Red in BGR format
    thickness = Keyword.get(opts, :thickness, 2)

    # Load the original image
    case Cv.imread(image_path) do
      {:error, error} ->
        {:error, error}
      image ->
      # Draw markers at change positions
      marked_image =
        changes
        |> Enum.reduce(image, fn {x, y}, acc_image ->
          # Draw circle at each change point
          Cv.circle(acc_image, {x, y}, marker_size, marker_color, thickness: thickness)
        end)

      # Save the result
      if Cv.imwrite(output_path, marked_image) do
        {:ok, output_path}
      else
        {:error, "Failed to save overlay image to: #{output_path}"}
      end
    end
  end

  @doc """
  Create a difference image showing the changes between two images.
  Useful for debugging and visualization.
  """
  def create_difference_image(image_path1, image_path2, output_path, opts \\ []) do
    threshold = Keyword.get(opts, :threshold, 30)
    blur_kernel = Keyword.get(opts, :blur_kernel, 5)

    img1 = load_and_preprocess_image(image_path1, blur_kernel)
    img2 = load_and_preprocess_image(image_path2, blur_kernel)

    # Calculate difference
    diff = Cv.absdiff(img1, img2)

    # Apply threshold
    {_, binary} = Cv.threshold(diff, threshold, 255, Cv.Constant.cv_THRESH_BINARY())

    # Convert back to 3-channel for saving as color image
    colored_diff = Cv.cvtColor(binary, Cv.Constant.cv_COLOR_GRAY2BGR())

    if Cv.imwrite(output_path, colored_diff) do
      {:ok, output_path}
    else
      {:error, "Failed to save difference image to: #{output_path}"}
    end
  end

  @doc """
  Get detailed information about detected changes including area and bounding box.
  """
  def detect_changes_detailed(image_paths, opts \\ []) do
    threshold = Keyword.get(opts, :threshold, 30)
    min_area = Keyword.get(opts, :min_area, 100)
    blur_kernel = Keyword.get(opts, :blur_kernel, 5)
    morph_kernel = Keyword.get(opts, :morph_kernel, 3)

    image_paths
    |> Enum.with_index()
    |> Enum.reduce({nil, []}, fn {path, index}, {prev_image, results} ->
      current_image = load_and_preprocess_image(path, blur_kernel)

      changes = if prev_image do
        find_change_details(prev_image, current_image, threshold, min_area, morph_kernel)
      else
        []
      end

      {current_image, [{index, changes} | results]}
    end)
    |> elem(1)
    |> Enum.reverse()
  end

  defp find_change_details(prev_image, current_image, threshold, min_area, morph_kernel) do
    # Calculate absolute difference between images
    diff = Cv.absdiff(prev_image, current_image)

    # Apply threshold to create binary image
    {_, binary} = Cv.threshold(diff, threshold, 255, Cv.Constant.cv_THRESH_BINARY())

    # Apply morphological operations
    kernel = Cv.getStructuringElement(
      Cv.Constant.cv_MORPH_ELLIPSE(),
      {morph_kernel, morph_kernel}
    )

    closed = Cv.morphologyEx(binary, Cv.Constant.cv_MORPH_CLOSE(), kernel)
    cleaned = Cv.morphologyEx(closed, Cv.Constant.cv_MORPH_OPEN(), kernel)

    # Find contours
    {contours, _hierarchy} = Cv.findContours(
      cleaned,
      Cv.Constant.cv_RETR_EXTERNAL(),
      Cv.Constant.cv_CHAIN_APPROX_SIMPLE()
    )

    # Get detailed information for each contour
    contours
    |> Enum.filter(fn contour ->
      area = Cv.contourArea(contour)
      area >= min_area
    end)
    |> Enum.map(fn contour ->
      area = Cv.contourArea(contour)
      {x, y, w, h} = Cv.boundingRect(contour)
      center = calculate_contour_center(contour)

      %{
        center: center,
        area: round(area),
        bounding_box: %{x: x, y: y, width: w, height: h},
        perimeter: round(Cv.arcLength(contour, true))
      }
    end)
  end

  @doc """
  Batch process multiple image sequences in parallel.
  """
  def detect_changes_batch(image_sequences, opts \\ []) do
    max_concurrency = Keyword.get(opts, :max_concurrency, System.schedulers_online())

    image_sequences
    |> Task.async_stream(
      fn {sequence_id, image_paths} ->
        {sequence_id, detect_changes(image_paths, opts)}
      end,
      max_concurrency: max_concurrency,
      timeout: :infinity
    )
    |> Enum.map(fn {:ok, result} -> result end)
    |> Map.new()
  end
end
