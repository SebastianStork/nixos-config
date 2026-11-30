{ pkgs, ... }:
{
  boot.initrd = {
    kernelModules = [
      "btusb"
      "uhid"
    ];
    # Append only the Glove80 bond at bootloader install time, not at build time
    secrets."/var/lib/bluetooth/00:1A:7D:DA:71:13/EF:8A:A4:61:F8:54/info" = null;

    systemd =
      let
        dbusDaemon = "${pkgs.dbus}/bin/dbus-daemon";
        bluetoothd = "${pkgs.bluez}/libexec/bluetooth/bluetoothd";
        initrdBluetoothBus = "unix:abstract=initrd-bluetooth";
        initrdBluetoothBusConfig = pkgs.writeText "initrd-bluetooth-dbus.conf" ''
          <!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
            "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
          <busconfig>
            <type>system</type>
            <listen>${initrdBluetoothBus}</listen>
            <auth>EXTERNAL</auth>
            <policy context="default">
              <deny user="*"/>
              <allow user="root"/>
            </policy>
            <policy user="root">
              <allow own="org.bluez"/>
              <allow send_destination="*"/>
              <allow receive_sender="org.freedesktop.DBus" receive_requested_reply="true"/>
            </policy>
          </busconfig>
        '';
        initrdBluetoothConfig = pkgs.writeText "initrd-bluetooth-main.conf" ''
          [Policy]
          AutoEnable=true
        '';
      in
      {
        storePaths = [
          dbusDaemon
          bluetoothd
          initrdBluetoothBusConfig
          initrdBluetoothConfig
        ];
        services =
          let
            initrdBluetoothUnit = {
              unitConfig.DefaultDependencies = false;
              before = [
                "initrd-switch-root.target"
                "shutdown.target"
              ];
              conflicts = [
                "initrd-switch-root.target"
                "shutdown.target"
              ];
            };
          in
          {
            initrd-bluetooth-dbus = initrdBluetoothUnit // {
              description = "Private D-Bus for initrd Bluetooth";
              serviceConfig = {
                Type = "forking";
                ExecStart = "${dbusDaemon} --config-file=${initrdBluetoothBusConfig} --fork --nopidfile";
              };
            };
            initrd-bluetooth = initrdBluetoothUnit // {
              description = "Glove80 Bluetooth support for LUKS unlock";
              wantedBy = [ "initrd.target" ];
              requires = [ "initrd-bluetooth-dbus.service" ];
              after = [
                "initrd-bluetooth-dbus.service"
                "initrd-nixos-copy-secrets.service"
                "systemd-modules-load.service"
              ];
              environment.DBUS_SYSTEM_BUS_ADDRESS = initrdBluetoothBus;
              serviceConfig = {
                ExecStart = "${bluetoothd} --nodetach --configfile=${initrdBluetoothConfig}";
                UMask = "0077";
              };
            };
          };
      };
  };
}
