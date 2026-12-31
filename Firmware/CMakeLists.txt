cmake_minimum_required(VERSION 3.22)
set(IDF_TARGET "esp32c6")
include($ENV{IDF_PATH}/tools/cmake/project.cmake)
idf_build_set_property(MINIMAL_BUILD ON)
set(PROJECT_VER "1")
project(nearby)

# GATT WRITE alone describes the characteristic to clients. The access callback
# cannot distinguish an ATT write command from a request. This dedicated server
# accepts requests only. Recheck these NimBLE switches when upgrading IDF.
idf_component_get_property(bluetooth bt COMPONENT_LIB)
target_compile_definitions(${bluetooth} PRIVATE
    MYNEWT_VAL_BLE_ATT_SVR_WRITE_NO_RSP=0
    MYNEWT_VAL_BLE_ATT_SVR_SIGNED_WRITE=0)
