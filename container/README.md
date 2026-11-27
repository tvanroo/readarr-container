# Readarr container

This image builds the original Readarr source using Docker BuildKit. The
Linux build keeps Readarr's upstream .NET 6 target. Build and test on a machine
that can run Linux amd64 images.

```bash
docker buildx build --platform linux/amd64 --load --tag readarr:0.4.19.2812 .
./container/smoke.sh readarr:0.4.19.2812
```

The app listens on port 8787 and stores its data in `/config`. It runs as
UID 99 and GID 100 by default, matching Unraid. Set Docker's `--user` option
if the host uses different ownership and give that user write access to
the config directory. For an existing installation, give the new container a
backup copy of its configuration for the first test. Match the original
container's paths to media and downloads when setting up its replacement.

Use a versioned image tag or digest when updating a deployment. Readarr
gets application updates by replacing the container with a newer image.
