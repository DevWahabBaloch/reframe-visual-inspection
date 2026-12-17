# Contributing

1. Run `./scripts/check.sh` before opening a pull request.
2. Edit C++ only in `native/computer_vision`, then run `./scripts/sync_native.sh`.
3. Edit the native contract in `pigeons/camera_api.dart`, then run
   `dart run pigeon --input pigeons/camera_api.dart`. Never edit generated files.
4. Use conventional commit messages.
5. Do not claim camera behaviour works on a device you have not tried it on.
