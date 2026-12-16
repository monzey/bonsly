{
  disko.devices.disk.vps = {
    device = "/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi0-0-0-0";
    type = "disk";
    content = {
      type = "gpt";
      partitions = {
        # Disko uses the whole disk as GRUB's BIOS target when EF02 is present.
        bios = {
          size = "1M";
          type = "EF02";
        };
        root = {
          size = "100%";
          label = "registeel-root";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };
}
