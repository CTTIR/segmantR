spectral_fixture <- function() {
  d <- c(2L,3L,2L,2L)
  list(values = array(seq_len(prod(d)), d), valid = array(TRUE,d),
       spatial = array(TRUE,d[c(1,2,4)]), band_valid = matrix(TRUE,2,2),
       quality = array(NA_integer_,d[c(1,2,4)]),
       frames = data.frame(frame_id = c("f1","f2"), slot = c(1L,46L),
         sequence_id = "s", acquisition_id = "a", time = c(0,2),
         capture_tick = c("5000","7000"), clock_id = "A", segment = 1L,
         timing_quality = "ordered"),
       bands = data.frame(native_index = c(18,41), wavelength = c(540,670)),
       geometry = list(origin = c(3,5), transform = diag(3)),
       quantity = list(domain = "reflectance", unit = "fraction", gain = 1,
                       offset = 0, applied = TRUE),
       provenance = list(source_sha256 = strrep("a",64), interpretation = "v1",
                        product = "stored"))
}
test_that("a checked crop retains native channels and source identity", {
  b <- spectral_fixture()
  a <- sg_from_hsi_block(b,46,c(2,1))
  expect_equal(a$plane$t,45L)
  expect_equal(a$bands$native_index,c(41,18))
  expect_equal(a$pixels[,,1],b$values[,,2,2])
  expect_error(sg_from_hsi_block(b,46,1.9),"whole")
  expect_error(sg_select_channel(a,1.9),"whole")
  expect_error(sg_from_hsi_block(b,2),"known slot")
  crop <- a[1:2,2:3]
  expect_identical(dim(crop$metadata$hsi_valid),c(2L,2L,2L))
  expect_equal(crop$metadata$hsi_geometry$origin,c(4,5))
})
test_that("excluded samples never contribute to proposals or scores", {
  b <- spectral_fixture()
  b$values[1,2,2,1] <- 0
  b$valid[2,3,1,1] <- FALSE
  a <- sg_from_hsi_block(b,1)
  z <- sg_select_channel(a,band_operation="ratio",band_a_nm=540,band_b_nm=670)
  expect_equal(sum(is.na(z$pixels)),2)
  mask <- suppressMessages(sg_segment_threshold(z,min_area=1L,
                        morphology=list(open=0L,fill_holes=FALSE)))
  rec <- sg_instance_proposals(mask,z)
  expect_identical(rec$labels,mask$labels)
  expect_identical(rec$status,"staged")
  expect_equal(sum(rec$valid),4)
  expect_error(sg_instance_proposals(mask,a),"does not match")
  expect_error(sg_evaluate_segmentation(mask,mask,valid=matrix(FALSE,2,3)),"No usable")
  ev <- suppressMessages(sg_evaluate_segmentation(mask,mask))
  expect_equal(attr(ev,"support")$excluded,2)
})
