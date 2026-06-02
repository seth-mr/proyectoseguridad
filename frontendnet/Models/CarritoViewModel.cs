namespace frontendnet.Models;

public class CarritoViewModel
{
    public List<CarritoLineaViewModel> Productos { get; set; } = [];

    public int TotalElementos => Productos.Sum(item => item.Cantidad);

    public decimal Total => Productos.Sum(item => item.Subtotal);
}