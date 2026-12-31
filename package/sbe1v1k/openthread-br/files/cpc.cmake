target_link_libraries(rcp-vendor-intf PRIVATE cpc)
target_compile_definitions(ot-posix-config INTERFACE
    OPENTHREAD_POSIX_CONFIG_SPINEL_VENDOR_INTERFACE_URL_PROTOCOL_NAME=\"spinel+cpc\")
