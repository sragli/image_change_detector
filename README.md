# ImageChangeDetector

Elixir module for detecting changes between consecutive images in a series.

## Installation

If [available in Hex](https://hex.pm/docs/publish), the package can be installed
by adding `image_change_detector` to your list of dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:image_change_detector, "~> 0.1.0"}
  ]
end
```

Documentation can be generated with [ExDoc](https://github.com/elixir-lang/ex_doc)
and published on [HexDocs](https://hexdocs.pm). Once published, the docs can
be found at <https://hexdocs.pm/image_change_detector>.

## Key Features

### Core Functions

`detect_changes/2` - Main function for processing image sequences
`detect_changes_from_binaries/2` - Process images from binary data
`detect_changes_between_pair/3` - Process individual image pairs

### Enhanced Features

`create_change_overlay/4` - Visualize changes with colored markers
`create_difference_image/4` - Generate difference images for debugging
`detect_changes_detailed/2` - Get detailed change information (area, bounding box, perimeter)
`detect_changes_batch/2` - Process multiple sequences in parallel

## Usage Examples

```elixir
# Basic change detection
image_paths = ["frame1.jpg", "frame2.jpg", "frame3.jpg"]
results = ImageChangeDetector.detect_changes(image_paths, 
  threshold: 10, 
  min_area: 100,
  morph_kernel: 3
)

# Get detailed information
detailed = ImageChangeDetector.detect_changes_detailed(image_paths)
# Returns: [{0, []}, {1, [%{center: {x, y}, area: 500, bounding_box: %{...}}]}]

# Parallel processing of multiple sequences
sequences = %{
  "camera1" => ["cam1_1.jpg", "cam1_2.jpg"],
  "camera2" => ["cam2_1.jpg", "cam2_2.jpg"]
}
batch_results = ImageChangeDetector.detect_changes_batch(sequences)
```
